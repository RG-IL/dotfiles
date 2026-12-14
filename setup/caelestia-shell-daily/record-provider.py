"""Keep the CLI's manifest name mapped to the installed package on migrations."""
import json
import os
from pathlib import Path
import shutil
import tempfile


def record(path):
    if not path.is_file():
        return
    original = path.read_bytes()
    state = json.loads(original)
    packages = state["packages"]
    if packages.get("caelestia-shell") != "caelestia-shell":
        return
    backup = Path(tempfile.mkdtemp(prefix="shell-provider-", dir=path.parent))
    shutil.copy2(path, backup / path.name)
    packages["caelestia-shell"] = "caelestia-shell-daily"
    candidate = backup / "new-state"
    candidate.write_text(json.dumps(state) + "\n")
    candidate.chmod(0o600)
    if path.read_bytes() != original:
        raise RuntimeError("Caelestia state changed during migration, retry later")
    candidate.replace(path)
    print(f"Updated package ownership. Backup at {backup}")


if __name__ == "__main__":
    record(Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
           / "caelestia/dots-state.json")
