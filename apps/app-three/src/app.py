import os
from datetime import datetime, timezone

from flask import Flask, jsonify

app = Flask(__name__)

APP_NAME = "App Three"
APP_VERSION = "1.0.0"
API_VERSION = "v1"
COMPUTE = "ECS Fargate"
APP_ENV = os.getenv("APP_ENV", "development")
STARTED_AT = datetime.now(timezone.utc).isoformat()


# The shared ALB does not rewrite paths, so every browser-reachable route also
# exists under /app-three/* next to the unprefixed route the target group's
# health check uses directly.
@app.route("/")
@app.route("/app-three")
@app.route("/app-three/")
def home():
    return jsonify({
        "application": APP_NAME,
        "message": "Terraform AWS Modular Demo (Fargate)",
        "compute": COMPUTE,
        "status": "running",
        "version": APP_VERSION,
        "environment": APP_ENV
    }), 200


@app.route("/health")
@app.route("/app-three/health")
def health():
    return jsonify({
        "status": "healthy",
        "application": APP_NAME
    }), 200


@app.route("/info")
@app.route("/app-three/info")
def info():
    return jsonify({
        "application": APP_NAME,
        "version": APP_VERSION,
        "api_version": API_VERSION,
        "compute": COMPUTE,
        "environment": APP_ENV,
        "started_at": STARTED_AT
    }), 200


@app.route("/version")
def version():
    return jsonify({
        "application": APP_NAME,
        "version": APP_VERSION,
        "api_version": API_VERSION
    }), 200


@app.route("/ready")
def ready():
    return jsonify({
        "status": "ready",
        "application": APP_NAME
    }), 200


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
