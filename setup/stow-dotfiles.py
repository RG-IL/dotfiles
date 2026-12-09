"""Back up conflicting paths and stow the dotfiles."""

import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile


def occupied(path):
    return path.is_symlink() or path.exists()


def conflicts(repo, home, layout):
    paths = set()
    for link in layout.rglob("*"):
        if not link.is_symlink():
            continue
        relative = link.relative_to(layout)
        for parent in reversed(relative.parents):
            dest = home / parent
            if occupied(dest) and (
                not dest.is_dir() or (dest.is_symlink() and dest.resolve() != (repo / parent).resolve())
            ):
                paths.add(parent)
                break
        else:
            dest = home / relative
            if occupied(dest) and dest.resolve() != (repo / relative).resolve():
                paths.add(relative)
    return sorted(paths)


def stow_dotfiles(repo, home, state):
    stow = ["stow", "--dir", str(repo), "--no-folding"]
    with tempfile.TemporaryDirectory(prefix="dotfiles-stow-") as layout:
        subprocess.run([*stow, "--target", layout, "."], check=True)
        blocked = conflicts(repo, home, Path(layout))

    backup = None
    saved = []
    try:
        if blocked:
            state.mkdir(parents=True, exist_ok=True)
            backup = Path(tempfile.mkdtemp(prefix="backup-", dir=state))
            for relative in blocked:
                original, copy = home / relative, backup / relative
                copy.parent.mkdir(parents=True, exist_ok=True)
                shutil.move(original, copy)
                saved.append(relative)
            print(f"Backed up setup conflicts to {backup}", flush=True)
        subprocess.run([*stow, "--target", str(home), "."], check=True)
    except (OSError, subprocess.CalledProcessError):
        for relative in reversed(saved):
            original = home / relative
            if not occupied(original):
                shutil.move(backup / relative, original)
        raise


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", type=Path)
    parser.add_argument("home", type=Path)
    parser.add_argument("state", type=Path)
    args = parser.parse_args()
    stow_dotfiles(args.repo.resolve(), args.home.resolve(), args.state.resolve())
