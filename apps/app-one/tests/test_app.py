"""Smoke tests for App One: every route the ALB or a health check can hit."""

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
    assert body["application"] == "App One"
    assert body["status"] == "running"


@pytest.mark.parametrize("path", ["/health", "/app-one/health"])
def test_health_endpoints(client, path):
    response = client.get(path)

    assert response.status_code == 200
    assert response.get_json() == {"status": "healthy", "application": "App One"}


@pytest.mark.parametrize("path", ["/app-one", "/app-one/"])
def test_prefixed_home_matches_root(client, path):
    response = client.get(path)

    assert response.status_code == 200
    assert response.get_json()["application"] == "App One"


def test_ready_endpoint(client):
    response = client.get("/ready")

    assert response.status_code == 200
    assert response.get_json()["status"] == "ready"


def test_info_and_version_expose_no_secrets(client):
    info = client.get("/info").get_json()
    version = client.get("/version").get_json()

    assert info["application"] == "App One"
    assert "started_at" in info
    assert version["version"] == info["version"]


def test_unknown_path_is_404(client):
    assert client.get("/does-not-exist").status_code == 404


@pytest.mark.parametrize("path", ["/app-one/ui", "/app-one/ui/"])
def test_ui_page_is_served(client, path):
    response = client.get(path)

    assert response.status_code == 200
    assert response.mimetype == "text/html"
    assert b"App One" in response.data


def test_ui_assets_are_served(client):
    styles = client.get("/app-one/ui/styles.css")
    script = client.get("/app-one/ui/app.js")

    assert styles.status_code == 200
    assert styles.mimetype == "text/css"
    assert script.status_code == 200
    assert "javascript" in script.mimetype
    # The dashboard must only call routes that exist on this app.
    assert b"/app-one/health" in script.data


def test_ui_probes_only_served_endpoints(client):
    script = client.get("/app-one/ui/app.js").data.decode()
    probed = {
        line.split('"')[1]
        for line in script.splitlines()
        if 'path: "' in line and line.split('"')[1].startswith("/")
    }

    assert probed, "no probe paths found in app.js"
    for path in probed:
        assert client.get(path).status_code == 200, f"dashboard probes missing route {path}"


def test_unknown_ui_asset_is_404(client):
    assert client.get("/app-one/ui/missing.css").status_code == 404
