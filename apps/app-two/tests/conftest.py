"""Test import path and a credential-free environment for App Two."""

import os
import sys
from pathlib import Path

SRC = Path(__file__).resolve().parents[1] / "src"
sys.path.insert(0, str(SRC))

# app.py reads these at import time. Clear them so the degraded path is tested
# deterministically instead of depending on the developer's shell.
for _name in ("DB_HOST", "DB_PORT", "DB_NAME", "DB_USER", "DB_PASSWORD"):
    os.environ.pop(_name, None)
