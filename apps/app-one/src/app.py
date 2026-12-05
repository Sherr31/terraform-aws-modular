
import os
from datetime import datetime, timezone
from pathlib import Path

from flask import Flask, jsonify, send_from_directory

app = Flask(__name__)

# Static dashboard assets. They live under src/ui/ so they ship inside the image,
# and are served on a prefixed route to keep every browser request inside
# /app-one/* - the ALB does not rewrite paths.
UI_DIR = Path(__file__).resolve().parent / "ui"

APP_NAME = "App One"
APP_VERSION = "1.1.0"
API_VERSION = "v1"
APP_ENV = os.getenv("APP_ENV", "development")
STARTED_AT = datetime.now(timezone.utc).isoformat()


@app.route("/")
def home():
    return jsonify({
        "application": APP_NAME,
        "message": "Terraform AWS Modular Demo",
        "status": "running",
        "version": APP_VERSION,
        "environment": APP_ENV
    }), 200


@app.route("/app-one")
@app.route("/app-one/")
def app_one_home():
    # The ALB forwards /app-one/* without rewriting the path.
    return home()


@app.route("/app-one/health")
def app_one_health():
    return health()


@app.route("/health")
def health():
    return jsonify({
        "status": "healthy",
        "application": APP_NAME
    }), 200


@app.route("/info")
def info():
    return jsonify({
        "application": APP_NAME,
        "version": APP_VERSION,
        "api_version": API_VERSION,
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


@app.route("/app-one/ui")
@app.route("/app-one/ui/")
def app_one_ui():
    return send_from_directory(UI_DIR, "index.html")


@app.route("/app-one/ui/<path:filename>")
def app_one_ui_asset(filename):
    return send_from_directory(UI_DIR, filename)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
