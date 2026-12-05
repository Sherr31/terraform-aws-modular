"""Smoke tests for App Two, including the database endpoints' failure paths.

The tests run without PostgreSQL: only the credential-missing branch of
/db-health is exercised, so no database is needed in CI.
"""

import pytest

from app import app


@pytest.fixture()
def client():
    app.config.update(TESTING=True)
    with app.test_client() as test_client:
        yield test_client


def test_home_returns_running_payload(client):
    response = client.get("/")

    assert response.status_code == 200
    body = response.get_json()
    assert body["application"] == "App Two"
    assert body["status"] == "running"


@pytest.mark.parametrize("path", ["/health", "/app-two/health"])
def test_health_endpoints(client, path):
    response = client.get(path)

    assert response.status_code == 200
    assert response.get_json() == {"status": "healthy", "application": "App Two"}


@pytest.mark.parametrize("path", ["/app-two", "/app-two/"])
def test_prefixed_home_matches_root(client, path):
    response = client.get(path)

    assert response.status_code == 200
    assert response.get_json()["application"] == "App Two"


def test_info_reports_database_not_configured(client):
    body = client.get("/info").get_json()

    assert body["application"] == "App Two"
    assert body["database_configured"] is False


def test_db_health_is_degraded_without_credentials(client):
    response = client.get("/db-health")

    assert response.status_code == 503
    assert response.get_json()["status"] == "degraded"


def test_unknown_path_is_404(client):
    assert client.get("/does-not-exist").status_code == 404


def test_prefixed_info_matches_root(client):
    assert client.get("/app-two/info").get_json() == client.get("/info").get_json()


def test_prefixed_db_health_matches_root(client):
    prefixed = client.get("/app-two/db-health")
    root = client.get("/db-health")

    assert prefixed.status_code == root.status_code == 503
    assert prefixed.get_json() == root.get_json()


@pytest.mark.parametrize("path", ["/app-two/ui", "/app-two/ui/"])
def test_ui_page_is_served(client, path):
    response = client.get(path)

    assert response.status_code == 200
    assert response.mimetype == "text/html"
    assert b"App Two" in response.data


def test_ui_assets_are_served(client):
    styles = client.get("/app-two/ui/styles.css")
    script = client.get("/app-two/ui/app.js")

    assert styles.status_code == 200
    assert styles.mimetype == "text/css"
    assert script.status_code == 200
    assert "javascript" in script.mimetype


def test_ui_probes_stay_behind_the_app_two_prefix(client):
    script = client.get("/app-two/ui/app.js").data.decode()
    probed = {
        line.split('"')[1]
        for line in script.splitlines()
        if 'path: "' in line and line.split('"')[1].startswith("/")
    }

    assert probed, "no probe paths found in app.js"
    for path in probed:
        # Anything unprefixed would be routed to App One by the ALB default action.
        assert path.startswith("/app-two"), f"dashboard probes unprefixed route {path}"
        assert client.get(path).status_code in (200, 503), f"dashboard probes missing route {path}"


def test_unknown_ui_asset_is_404(client):
    assert client.get("/app-two/ui/missing.css").status_code == 404
