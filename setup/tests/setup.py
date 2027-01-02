"""Local fixtures only. Never call pacman, sudo, systemd or a network updater."""
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[2]


class SetupTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.home = Path(work.name)
        self.state = self.home / ".local/state"

    def test_wifi_ignores_invalid_rows_and_preserves_colons(self):
        scan = runpy.run_path(ROOT / ".local/bin/wifi")["scan"]
        prefix = ":90:WPA2:00:11:22:33:44:55:"
        output = prefix + "bad\u2028name\nshort\n\n" + prefix + "Cafe:West\n"
        with patch("subprocess.check_output", return_value=output):
            self.assertEqual([row[3] for row in scan()], ["Cafe:West"])

    def test_ownership_is_repeatable_and_keeps_files(self):
        self.check_ownership("components", "")

    def test_legacy_state_with_cli2_manifest(self):
        self.check_ownership("groups.members", '[[groups]]\nname="compositor"\n')

    def check_ownership(self, section, header):
        migrate = runpy.run_path(ROOT / "setup/own-configs.py")["migrate"]
        state = self.state / "caelestia"
        (state / "dots").mkdir(parents=True)
        (state / "dots/manifest.toml").write_text(header +
            f'[[{section}]]\nname="hypr"\npackages=["hyprland","git"]\n'
            f'[[{section}]]\nname="tools"\npackages=["git"]\n')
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

    def test_opencode_service_password(self):
        provision = runpy.run_path(ROOT / "setup/opencode-service.py")["provision"]
        first = self.home / "one/service.json"
        second = self.home / "two/service.json"
        provision(first)
        provision(second)
        password = json.loads(first.read_text())["password"]
        self.assertGreaterEqual(len(password), 43)
        self.assertNotEqual(password, json.loads(second.read_text())["password"])
        self.assertEqual(first.stat().st_mode & 0o777, 0o600)

        config = {"password": password, "port": 4096}
        first.write_text(json.dumps(config))
        provision(first)
        self.assertEqual(json.loads(first.read_text()), config)
        provision(first, rotate=True)
        updated = json.loads(first.read_text())
        self.assertNotEqual(updated["password"], password)
        self.assertEqual(updated["port"], 4096)
        self.assertEqual(first.stat().st_mode & 0o777, 0o600)

    def test_fresh_stow_and_repeat(self):
        repo = self.home / "dotfiles"
        files = subprocess.check_output(["git","ls-files","-co","--exclude-standard","-z"],cwd=ROOT)
        for name in files.decode().strip("\0").split("\0"):
            if not os.path.lexists(ROOT / name):
                continue
            path = repo / name
            path.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(ROOT/name, path, follow_symlinks=False)
        (repo / ".config/opencode/service.json").write_text('{"password":"fixture"}')
        env = {"HOME":str(self.home),"PATH":"/usr/bin","CODEX_HOME":str(self.home/".codex")}
        for _ in range(2):
            subprocess.run(["python3",repo/"setup/stow-dotfiles.py",repo,self.home,self.state],env=env,check=True)
            subprocess.run(["python3",repo/"setup/opencode-service.py"],env=env,check=True)
            service = self.home / ".config/opencode/service.json"
            self.assertFalse(service.is_symlink())
            self.assertNotEqual(json.loads(service.read_text())["password"], "fixture")
            subprocess.run([repo/"setup/link-tools"],env=env,check=True)
        self.assertTrue((self.home/".codex/skills/caelestia-shell/SKILL.md").is_file())
        self.assertTrue((self.home/".local/bin/caelestia-shell-update").is_file())
        self.assertFalse((self.home/".config/systemd/user/default.target.wants/tailscale-systray.service").is_symlink())
        self.assertFalse((self.home/".config/systemd/user/timers.target.wants/wispr-flow-update.timer").is_symlink())

    def test_status_visibility_with_glow(self):
        patch = runpy.run_path(ROOT/"setup/wispr-picker.py")
        lookup = "i.screen.getDisplayNearestPoint((0,j.E$)())"
        bundle = f'{lookup};{lookup};title:"Flow Context Menu";{lookup};Z.RA.contextMenuScreenId'
        patched = patch["picker_displays"](bundle)
        self.assertEqual(patched.count("wisprPickerGeometry.cursorPoint((0,j.E$)())"), 2)
        self.assertTrue(patched.startswith(lookup + ";"))
        suppress = patch["suppress_native_pill"]
        fixture = """
            const state = {wanted: false, surface: true};
            function reconcile() {
                const visible = state.wanted && state.surface;
                if (visible) original.showInactive();
                else original.hide();
            }
            state.reconcile = reconcile;
            win.show = () => {
                state.wanted = true;
                if (state.surface) return original.show();
                reconcile();
            };
            win.showInactive = () => {
                state.wanted = true;
                if (state.surface) return original.showInactive();
                reconcile();
            };
        """
        for invalid in ("", fixture + fixture):
            with self.assertRaises(SystemExit):
                suppress(invalid)
        subprocess.run(["node", ROOT/"setup/tests/wispr-picker.cjs"],
                       input=suppress(fixture), text=True, check=True)

    def test_glow_requires_own_layer(self):
        ready = runpy.run_path(ROOT/".config/wispr-flow/edge-glow/bridge.py")["renderer_ready"]
        layer = {"namespace": "superwhisper-edge-glow", "pid": 42}
        layers = {"HDMI": {"levels": {"3": [layer]}}}
        with patch("subprocess.check_output", return_value=json.dumps(layers)):
            with patch.object(Path, "read_text", return_value="41 43"):
                self.assertFalse(ready(123))
            with patch.object(Path, "read_text", return_value="41 42"):
                self.assertTrue(ready(123))

    def test_glow_handoff_requires_real_listening_and_a_mapped_layer(self):
        run = runpy.run_path(ROOT/".config/wispr-flow/edge-glow/bridge.py")["run_indicator"]
        for states, ready in [([], True), (["processing", "idle"], True),
                              (["listening"], False), (["listening"], True),
                              (["listening", "idle"], True)]:
            with self.subTest(states=states, ready=ready):
                electron, renderer, meter = Mock(), Mock(), Mock()
                electron.poll.return_value = None
                renderer.poll.side_effect = [None, 1]
                meter.stdout.read1.return_value = b""
                log = [f"12:34:56.123 › updateDictationStatus: {state}" for state in states]
                with patch("subprocess.Popen", side_effect=[renderer, meter]) as start, patch("os.set_blocking"), patch.dict(
                        run.__globals__, renderer_ready=lambda pid: ready):
                    run(electron, log)
                frames = [json.loads(call.args[0]) for call in renderer.stdin.write.call_args_list]
                if "listening" not in states:
                    self.assertFalse(frames)
                    self.assertEqual(start.call_count, 1)
                else:
                    self.assertEqual([frame["visible"] for frame in frames], [s == "listening" for s in states])
                if states == ["listening"] and ready:
                    electron.stdin.write.assert_called_once_with(b"1")
                else:
                    electron.stdin.write.assert_not_called()
                electron.stdin.close.assert_called_once()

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
        identity = w["picker_identity"](vendor)
        old = w["build_id"](identity,source)
        stamp.write_text(old)
        def release(repo, matches):
            self.assertEqual(repo, "srivasv/wispr-flow-linux")
            self.assertTrue(matches(f"wispr-flow-1.6.1959-1.0.38-{w['ARCH']}.AppImage"))
            return "v1", {"digest": vendor}
        w["release_asset"] = release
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
        new = w["build_id"](identity,target)
        self.assertNotEqual(new,old)
        self.assertEqual(new,w["build_id"](identity,source))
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
