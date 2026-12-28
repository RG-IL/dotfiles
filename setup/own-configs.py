"""Transfer existing official deployments to Stow without redeploying the desktop."""
import json
import os
from pathlib import Path
import shutil
import tempfile
import tomllib


def migrate(state_dir, repo):
    path = state_dir / "caelestia/dots-state.json"
    if not path.is_file():
        return
    original = path.read_bytes()
    state = json.loads(original)
    components = {"hypr", "fastfetch", "btop"}
    files = {dest: src for dest, src in state["deployed_files"].items()
             if src.split("/")[0] in components}
    if not files and not components.intersection(state["enabled_components"]):
        return

    manifest = tomllib.loads((path.parent / "dots/manifest.toml").read_text())
    kept = set(manifest.get("packages", []))
    removed = set()
    members = manifest.get("components")
    if members is None:
        # CLI 2 can refresh the manifest before migrating a legacy state file.
        members = [member for group in manifest["groups"] for member in group["members"]]
    for component in members:
        if component["name"] in components:
            removed.update(component.get("packages", []))
        elif component["name"] in state["enabled_components"]:
            kept.update(component.get("packages", []))
    required = removed - kept
    missing = required - set((repo / "packages.txt").read_text().splitlines())
    if missing:
        raise RuntimeError(f"Add these packages to packages.txt first: {sorted(missing)}")

    backup = Path(tempfile.mkdtemp(prefix="ownership-", dir=path.parent))
    shutil.copy2(path, backup / path.name)
    for dest, src in files.items():
        if ".." in Path(src).parts or not (repo / ".config" / src).is_file():
            raise RuntimeError(f"No matching personal file for {src}")
        if Path(dest).is_file():
            (backup / src).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(dest, backup / src)
        del state["deployed_files"][dest]
    state["enabled_components"] = [c for c in state["enabled_components"] if c not in components]
    for package in required:
        state["packages"].pop(package, None)
    if path.read_bytes() != original:
        raise RuntimeError("Caelestia was updated during migration, retry later")
    candidate = backup / "new-state"
    candidate.write_text(json.dumps(state) + "\n")
    candidate.chmod(0o600)
    candidate.replace(path)
    print(f"Transferred {len(files)} paths to dotfiles. Backup at {backup}")


if __name__ == "__main__":
    migrate(Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state"),
            Path(__file__).resolve().parents[1])
