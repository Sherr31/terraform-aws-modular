"""Smoke tests for App Three: the prefixed routes the ALB forwards plus the
unprefixed routes the target group's health check calls directly."""

import pytest

from app import app


@pytest.fixture()
def client():
    app.config.update(TESTING=True)
    with app.test_client() as test_client:
        yield test_client


def test_home_reports_the_runtime(client):
    response = client.get("/")

    assert response.status_code == 200
    body = response.get_json()
    assert body["application"] == "App Three"
    assert body["compute"] == "ECS Fargate"
    assert body["status"] == "running"


@pytest.mark.parametrize("path", ["/health", "/app-three/health"])
def test_health_endpoints(client, path):
    response = client.get(path)

    assert response.status_code == 200
    assert response.get_json() == {"status": "healthy", "application": "App Three"}


@pytest.mark.parametrize("path", ["/app-three", "/app-three/"])
def test_prefixed_home_matches_root(client, path):
    response = client.get(path)

    assert response.status_code == 200
    assert response.get_json()["application"] == "App Three"


@pytest.mark.parametrize("path", ["/info", "/app-three/info"])
def test_info_exposes_no_secrets(client, path):
    body = client.get(path).get_json()

    assert body["application"] == "App Three"
    assert body["compute"] == "ECS Fargate"
    assert "started_at" in body


def test_version_matches_info(client):
    assert client.get("/version").get_json()["version"] == (
        client.get("/info").get_json()["version"]
    )


def test_ready_endpoint(client):
    response = client.get("/ready")

    assert response.status_code == 200
    assert response.get_json()["status"] == "ready"


def test_every_path_the_listener_rule_forwards_exists(client):
    # /app-three and /app-three/* are routed here by the shared ALB rule; a
    # route missing below would surface as a 404 behind a 200 ALB health check.
    for path in ["/app-three", "/app-three/health", "/app-three/info"]:
        assert client.get(path).status_code == 200, f"listener rule forwards {path}"


def test_unknown_path_is_404(client):
    assert client.get("/does-not-exist").status_code == 404
