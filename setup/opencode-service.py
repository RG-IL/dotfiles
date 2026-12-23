"""Provision a private password for OpenCode's managed background service."""

import argparse
import json
import os
from pathlib import Path
import secrets
import tempfile


def provision(path, *, rotate=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    config = json.loads(path.read_text()) if path.exists() else {}
    if not rotate and config.get("password"):
        path.chmod(0o600)
        return

    config["password"] = secrets.token_urlsafe(32)
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        staged = Path(tmp) / "service.json"
        staged.touch(mode=0o600)
        staged.write_text(json.dumps(config, indent=2) + "\n")
        staged.replace(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rotate", action="store_true", help="Replace an existing password")
    args = parser.parse_args()
    root = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    provision(root / "opencode/service.json", rotate=args.rotate)
