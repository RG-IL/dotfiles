#!/usr/bin/env python3
"""Build the glow-enabled AppImage from the latest Wispr Flow Linux release."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tempfile
from urllib.request import Request, urlopen

DATA = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "wispr-flow"
GLOW = Path(__file__).resolve().parents[1] / ".config/wispr-flow/edge-glow"
SOURCES = ("bridge.py", "meter.py", "indicator-bus.conf")
IMAGE = DATA / "Wispr-Flow-Edge-Glow.AppImage"
STAMP = DATA / "upstream-appimage.sha256"
TOOL = DATA / "appimagetool"
TOOL_RELEASE = DATA / "appimagetool-release.json"
PREVIOUS = DATA / "previous"
REJECTED = DATA / "rolled-back-upstream.sha256"
ARCH = platform.machine()
BRIDGE = Path("usr/lib/wispr-flow/edge-glow")
RENDERER_VERSION = "1.4.1"
RENDERER_ARCHIVE_DIGESTS = {
    "x86_64": "4aa280392b97efc4f2eff2e7c91028c5a90197c87cd449b10cb576828b41cbfb",
    "aarch64": "e14e12a9a66cff2a7173dc3be8c0ee45250dd6139d252b32c32f94d1f4a917b4",
}
EXEC_LINE = 'exec "$electron_bin" "${electron_args[@]}" "$@" >> "$log_file" 2>&1'
WRAPPER = '''if [[ ${WISPR_EDGE_GLOW:-1} != 0 && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} &&
      -n ${WAYLAND_DISPLAY:-} ]] && command -v python3 >/dev/null; then
  exec python3 "$app_dir/edge-glow/bridge.py" "$log_file" \\
    "$electron_bin" "${electron_args[@]}" "$@" >> "$log_file" 2>&1
fi
'''


def release_asset(repo, matches, *, stable_tag=False):
    endpoint = "releases?per_page=30" if stable_tag else "releases/latest"
    request = Request(f"https://api.github.com/repos/{repo}/{endpoint}",
                      headers={"Accept": "application/vnd.github+json"})
    with urlopen(request, timeout=30) as response:
        release = json.load(response)
    if stable_tag:
        release = next((item for item in release
                        if not item["draft"] and not item["prerelease"]
                        and re.fullmatch(r"v?\d+\.\d+\.\d+", item["tag_name"])), None)
        if release is None:
            raise RuntimeError(f"No stable tagged release in {repo}")
    assets = [asset for asset in release["assets"] if matches(asset["name"])]
    if len(assets) != 1 or not (assets[0].get("digest") or "").startswith("sha256:"):
        raise RuntimeError(f"No unique SHA-256-verified AppImage in {repo}")
    return release["tag_name"], assets[0]


def download(asset, path):
    with path.open("xb") as out:
        subprocess.run(["curl", "--fail", "--silent", "--show-error", "--location",
                        "--proto", "=https", "--proto-redir", "=https",
                        "--connect-timeout", "15", "--max-time", "300",
                        asset["browser_download_url"]], check=True, stdout=out)
    with path.open("rb") as downloaded:
        digest = hashlib.file_digest(downloaded, "sha256").hexdigest()
    if "sha256:" + digest != asset["digest"]:
        raise RuntimeError(f"Digest mismatch for {asset['name']}")
    path.chmod(0o755)


def run(*args, cwd=None, env=None):
    subprocess.run(args, cwd=cwd, env=env, check=True, stdout=subprocess.DEVNULL)


def update_packager(work):
    tag, asset = release_asset("AppImage/appimagetool",
                               lambda name: name == f"appimagetool-{ARCH}.AppImage",
                               stable_tag=True)
    release = json.dumps({"tag": tag, "digest": asset["digest"]}) + "\n"
    if TOOL.is_file() and TOOL_RELEASE.is_file() and TOOL_RELEASE.read_text() == release:
        return

    candidate = work / TOOL.name
    metadata = work / TOOL_RELEASE.name
    download(asset, candidate)
    run(candidate, "--appimage-offset")
    metadata.write_text(release)
    TOOL_RELEASE.unlink(missing_ok=True)
    candidate.replace(TOOL)
    metadata.replace(TOOL_RELEASE)
    print(f"Installed appimagetool {tag}.")


def glow_digest(directory):
    digest = hashlib.sha256()
    for name in SOURCES:
        content = (directory / name).read_bytes()
        if name.endswith(".py"):
            compile(content, name, "exec")
        digest.update(hashlib.sha256(content).digest())
    return digest.hexdigest()


def build_id(upstream, directory=None):
    directory = directory or GLOW
    return upstream + " glow:" + glow_digest(directory)


def extract_glow(image, work):
    work.mkdir()
    run(image, "--appimage-extract", str(BRIDGE / "*"), cwd=work)
    return work / "squashfs-root" / BRIDGE


def install_glow_payload(work, target):
    if IMAGE.is_file():
        # Preserve the working renderer and its libraries, but use current source.
        existing = extract_glow(IMAGE, work / "payload")
        shutil.copytree(existing, target)
    else:
        digest = RENDERER_ARCHIVE_DIGESTS.get(ARCH)
        if digest is None:
            raise RuntimeError(f"No Wispr Flow Glow renderer for {ARCH}")
        target.mkdir(parents=True)
        release = f"superwhisper-omarchy-{ARCH}-{RENDERER_VERSION}"
        archive = work / f"{release}.tar.zst"
        download({
            "name": archive.name,
            "browser_download_url": f"https://tux.superwhisper.com/{ARCH}/v{RENDERER_VERSION}/{archive.name}",
            "digest": f"sha256:{digest}",
        }, archive)
        renderer = target / "superwhisper-indicator"
        with renderer.open("xb") as out:
            subprocess.run(["tar", "--zstd", "-xOf", archive, f"{release}/app/bin/{renderer.name}"],
                           check=True, stdout=out)
        renderer.chmod(0o755)

    for name in SOURCES:
        shutil.copy2(GLOW / name, target / name)
    if not os.access(target / "superwhisper-indicator", os.X_OK):
        raise RuntimeError("Missing executable glow renderer")


def current_build(work):
    if not IMAGE.is_file() or not STAMP.is_file():
        return None
    installed = STAMP.read_text().strip()
    if " glow:" not in installed:
        # Migrate a vendor-only stamp from the actual bundled files.
        installed = build_id(installed, extract_glow(IMAGE, work / "legacy"))
        stamp = work / "legacy-stamp"
        stamp.write_text(installed + "\n")
        stamp.replace(STAMP)
    return installed


def save_previous(work):
    backup = work / PREVIOUS.name
    backup.mkdir()
    os.link(IMAGE, backup / IMAGE.name)
    if STAMP.is_file():
        shutil.copy2(STAMP, backup / STAMP.name)

    retired = work / "retired"
    if PREVIOUS.exists():
        PREVIOUS.rename(retired)
    try:
        backup.rename(PREVIOUS)
    except OSError:
        if retired.exists():
            retired.rename(PREVIOUS)
        raise


def replace_installed(image, digest):
    # Invalidate the stamp first so an interruption cannot leave a stale match.
    STAMP.unlink(missing_ok=True)
    image.replace(IMAGE)
    if digest is not None:
        digest.replace(STAMP)


def rollback():
    previous_image = PREVIOUS / IMAGE.name
    if not previous_image.is_file():
        raise RuntimeError("No previous AppImage is available yet")
    with tempfile.TemporaryDirectory(dir=DATA, prefix=".rollback-") as temp:
        work = Path(temp)
        replacement = work / IMAGE.name
        os.link(previous_image, replacement)
        previous_stamp = PREVIOUS / STAMP.name
        stamp = work / STAMP.name
        if previous_stamp.is_file():
            shutil.copy2(previous_stamp, stamp)
        if STAMP.is_file() and (not stamp.exists() or STAMP.read_bytes() != stamp.read_bytes()):
            rejected = work / REJECTED.name
            shutil.copy2(STAMP, rejected)
            rejected.replace(REJECTED)
        replace_installed(replacement, stamp if stamp.exists() else None)
    print("Restored the previous Wispr Flow AppImage. Automatic updates skip the rolled-back release.")


def patch_pickers(work, appdir):
    archive = appdir / "usr/lib/wispr-flow/resources/app.asar"
    tree = work / "contents"
    asar = ("npx", "--yes", "@electron/asar@4.3.4")
    run(*asar, "extract", archive, tree)
    run(sys.executable, Path(__file__).with_name("wispr-picker.py"), tree)
    # Keep the release's native libraries in app.asar.unpacked intact.
    rebuilt = work / "app.asar"
    run(*asar, "pack", tree, rebuilt, "--unpack", "*.node")
    rebuilt.replace(archive)


def picker_identity(digest):
    for suffix in ("py", "js"):
        patch = Path(__file__).with_name(f"wispr-picker.{suffix}")
        digest += f" picker-{suffix}:" + hashlib.sha256(patch.read_bytes()).hexdigest()
    return digest


def update():
    tag, asset = release_asset("srivasv/wispr-flow-linux",
                               lambda name: name.endswith(f"-{ARCH}.AppImage"))
    with tempfile.TemporaryDirectory(dir=DATA, prefix=".update-") as temp:
        work = Path(temp)
        identity = picker_identity(asset["digest"])
        desired = build_id(identity)
        if current_build(work) == desired:
            return
        if IMAGE.is_file() and REJECTED.is_file() and REJECTED.read_text().strip() in (desired, asset["digest"]):
            print(f"Skipping the rolled-back Wispr Flow release ({tag}).")
            return
        update_packager(work)
        upstream = work / "upstream.AppImage"
        download(asset, upstream)

        run(upstream, "--appimage-extract", cwd=work)
        appdir = work / "squashfs-root"
        for directory, _, _ in os.walk(appdir):
            Path(directory).chmod(0o755)
        patch_pickers(work, appdir)
        install_glow_payload(work, appdir / BRIDGE)

        launcher = appdir / "AppRun"
        script = launcher.read_text()
        if script.count(EXEC_LINE) != 1 or "edge-glow/bridge.py" in script:
            raise RuntimeError(f"Unsupported AppRun in {tag}")
        launcher.write_text(script.replace(EXEC_LINE, WRAPPER + EXEC_LINE))
        run("bash", "-n", launcher)

        # Reuse the verified release's runtime to keep repacking self-contained.
        offset = int(subprocess.check_output([upstream, "--appimage-offset"]))
        if not 0 < offset < upstream.stat().st_size:
            raise RuntimeError(f"Invalid AppImage runtime offset in {tag}")
        runtime = work / "appimage-runtime"
        with upstream.open("rb") as source:
            runtime.write_bytes(source.read(offset))

        replacement = work / IMAGE.name
        run(TOOL, "--runtime-file", runtime, appdir, replacement, env={**os.environ, "ARCH": ARCH,
            "APPIMAGE_EXTRACT_AND_RUN": "1"})
        run(replacement, "--appimage-offset")
        checked = extract_glow(replacement, work / "verify")
        if build_id(identity, checked) != desired or not os.access(checked / "superwhisper-indicator", os.X_OK):
            raise RuntimeError("Rebuilt AppImage does not match the requested Glow build")
        stamp = work / "digest"
        stamp.write_text(desired + "\n")
        if IMAGE.is_file():
            save_previous(work)
        replace_installed(replacement, stamp)
        print(f"Installed {tag} with the bundled glow. The next launch uses the update.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--install", action="store_true", help="Build the first AppImage using the dotfiles glow bridge")
    mode.add_argument("--rollback", action="store_true", help="Restore the previous installed AppImage")
    args = parser.parse_args()
    if args.install:
        DATA.mkdir(parents=True, exist_ok=True)
    elif not DATA.is_dir():
        raise SystemExit("Run install-wispr-flow-glow to install the glow-enabled AppImage first.")
    with (DATA / ".update.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            if not args.install and not IMAGE.is_file():
                raise RuntimeError("Run install-wispr-flow-glow to install the glow-enabled AppImage first.")
            if args.rollback:
                rollback()
            elif not args.install or not IMAGE.is_file():
                update()
        except (OSError, ValueError, KeyError, RuntimeError, subprocess.SubprocessError) as error:
            raise SystemExit(f"Wispr Flow update failed: {error}") from error
