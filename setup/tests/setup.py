"""Local fixtures only. Never call pacman, sudo, systemd or a network updater."""
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]


class SetupTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.home = Path(work.name)
        self.state = self.home / ".local/state"

    def test_ownership_is_repeatable_and_keeps_files(self):
        migrate = runpy.run_path(ROOT / "setup/own-configs.py")["migrate"]
        state = self.state / "caelestia"
        (state / "dots").mkdir(parents=True)
        (state / "dots/manifest.toml").write_text(
            '[[components]]\nname="hypr"\npackages=["hyprland","git"]\n'
            '[[components]]\nname="tools"\npackages=["git"]\n')
        user = self.home / "hyprland.lua"
        user.write_text("personal")
        db = state / "dots-state.json"
        db.write_text(json.dumps(dict(enabled_components=["hypr","tools"],
                                      packages={"hyprland":"hyprland","git":"git"},
                                      deployed_files={str(user):"hypr/hyprland.lua","other":"tools/other"})))
        for _ in range(2):
            migrate(self.state, ROOT)
        data = json.loads(db.read_text())
        self.assertEqual(data["enabled_components"], ["tools"])
        self.assertEqual(data["packages"], {"git":"git"})
        self.assertEqual(data["deployed_files"], {"other":"tools/other"})
        self.assertEqual(user.read_text(), "personal")
        self.assertEqual(len(list(state.glob("ownership-*/dots-state.json"))),1)

    def test_shell_provider_migration(self):
        record = runpy.run_path(ROOT / "setup/caelestia-shell-daily/record-provider.py")["record"]
        path = self.home / "dots-state.json"
        record(path)
        self.assertFalse(path.exists())
        old = {"packages": {"caelestia-shell": "caelestia-shell", "caelestia-cli": "caelestia-cli"},
               "enabled_components": ["tools"]}
        path.write_text(json.dumps(old))
        record(path)
        record(path)
        backups = list(self.home.glob("shell-provider-*/dots-state.json"))
        self.assertEqual(len(backups), 1)
        self.assertEqual(json.loads(backups[0].read_text()), old)
        old["packages"]["caelestia-shell"] = "caelestia-shell-daily"
        self.assertEqual(json.loads(path.read_text()), old)

    def test_fresh_stow_and_repeat(self):
        repo = self.home / "dotfiles"
        files = subprocess.check_output(["git","ls-files","-co","--exclude-standard","-z"],cwd=ROOT)
        for name in files.decode().strip("\0").split("\0"):
            if not os.path.lexists(ROOT / name):
                continue
            path = repo / name
            path.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(ROOT/name, path, follow_symlinks=False)
        env = {"HOME":str(self.home),"PATH":"/usr/bin","CODEX_HOME":str(self.home/".codex")}
        for _ in range(2):
            subprocess.run(["python3",repo/"setup/stow-dotfiles.py",repo,self.home,self.state],env=env,check=True)
            subprocess.run([repo/"setup/link-tools"],env=env,check=True)
        self.assertTrue((self.home/".codex/skills/caelestia-shell/SKILL.md").is_file())
        self.assertTrue((self.home/".local/bin/caelestia-shell-update").is_file())
        self.assertFalse((self.home/".config/systemd/user/default.target.wants/tailscale-systray.service").is_symlink())
        self.assertFalse((self.home/".config/systemd/user/timers.target.wants/wispr-flow-update.timer").is_symlink())

    def test_glow_only_change_and_rollback(self):
        with patch.dict(os.environ, {"XDG_DATA_HOME":str(self.home)}):
            w = runpy.run_path(ROOT/"setup/wispr-flow.py")["update"].__globals__
        source = self.home / "src"
        shutil.copytree(w["GLOW"],source)
        w["GLOW"] = source
        image, stamp = w["IMAGE"], w["STAMP"]
        image.parent.mkdir()
        image.write_bytes(b"previous image")
        vendor = "sha256:" + "1"*64
        old = w["build_id"](vendor,source)
        stamp.write_text(old)
        w["release_asset"] = lambda *args: ("v1", {"digest": vendor})
        w["download"] = lambda *args: self.fail("unchanged build downloaded")
        w["update"]()
        previous = self.home/"old"
        shutil.copytree(source,previous)
        renderer = previous/"superwhisper-indicator"
        renderer.touch(mode=0o755)
        w["extract_glow"] = lambda *args: previous
        bridge = source/"bridge.py"
        bridge.write_text(bridge.read_text()+"\n# edited\n")
        target = self.home/"new"
        w["install_glow_payload"](self.home,target)
        new = w["build_id"](vendor,target)
        self.assertNotEqual(new,old)
        self.assertEqual(new,w["build_id"](vendor,source))
        w["save_previous"](self.home)
        candidate = self.home/"image"
        candidate.write_bytes(b"new image")
        digest = self.home/"digest"
        digest.write_text(new)
        w["replace_installed"](candidate,digest)
        w["rollback"]()
        self.assertEqual(image.read_bytes(),b"previous image")
        self.assertEqual(stamp.read_text(),old)
        self.assertEqual(w["REJECTED"].read_text(),new)
        w["update"]()


if __name__ == "__main__":
    unittest.main()
