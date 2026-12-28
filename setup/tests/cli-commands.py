"""Check the desktop's command vocabulary without executing any desktop actions."""
import json
import os
from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[2]
cli = os.environ.get("CAELESTIA_TEST_CLI", "/usr/bin/caelestia")
bindings = (root / ".config/hypr/hyprland/keybinds.lua").read_text()
personal = (root / ".config/caelestia/hypr-user.lua").read_text()
utils = (root / ".config/hypr/utils/functions.lua").read_text()
assert 'hl.bind("SUPER + D", hl.dsp.global("caelestia:dashboard")' in personal
assert "caelestia shell ipc toaster error " in utils
assert "caelestia:screenshot" not in bindings
assert "caelestia install " not in (root / "setup.sh").read_text()
settings = json.loads((root / ".config/caelestia/shell.json").read_text())
assert "variants" not in settings["launcher"]["useFuzzy"]
assert "smartScheme" not in settings["services"]
assert "slurp" in (root / "packages.txt").read_text().splitlines()

# Probe only known command paths. Never evaluate a command from a config file.
for command, options in {
    "shell stop": [""],
    "shell ipc": ["toaster error"],
    "screenshot": ["screen -c", "region -e", '-g "$geometry" -e'],
    "record toggle": ["", "-s", "region"],
    "record start": ["screen", "region", "-s"],
    "record stop": [],
    "clipboard pick": [""],
    "clipboard delete": [""],
    "emoji pick": [""],
    "scheme set": ["-n"],
}.items():
    help_text = subprocess.check_output([cli, *command.split(), "--help"], text=True)
    assert f"caelestia {command}" in help_text, command
    for option in options:
        if command not in ("record start", "scheme set", "shell ipc"):
            invocation = ("caelestia " + command + " " + option).rstrip()
            assert invocation + '"' in bindings or invocation + "'" in bindings, invocation
        for token in option.split():
            if token.startswith("-") or token in ("screen", "region"):
                assert token in help_text, (command, token)

if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and not os.environ.get("CAELESTIA_TEST_CLI"):
    registered = json.loads(subprocess.check_output(["hyprctl", "globalshortcuts", "-j"]))
    required = set(re.findall(r'hl\.dsp\.global\("(caelestia:[\w-]+)"', bindings + personal))
    missing = required - {item["name"] for item in registered}
    assert not missing, missing
    ipc = subprocess.check_output([cli, "shell", "ipc"], text=True)
    assert "function error(" in ipc.split("target toaster\n", 1)[1].split("target ", 1)[0]
print("CLI command and shortcut checks passed.")
