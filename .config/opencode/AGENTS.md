# Agent Instructions

### rules

Never, and I mean never, remove JumpGame and JumpGame_Github
ALWAYS USE UNSLOP SKILL

For Raphael's Caelestia Shell or launcher, load the `caelestia-shell` skill before editing or updating it.

### sudo

Before using sudo, check whether passwordless sudo is enabled with `sudo -n true`. If it fails, open Caelestia's Passwordless Sudo entry in a background terminal:

```sh
cael_config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
cael_menu_bin="$cael_config_home/quickshell/caelestia/assets/menu/bin"
PATH="$cael_config_home/caelestia/menu/bin:$cael_menu_bin:$PATH"   "$cael_menu_bin/menu-term" menu-sudo-passwordless
```

The active Caelestia build provides the menu commands. Keep both directories on `PATH` so the prompt and `menu-show-done` can run. I confirm in the floating terminal, which enables passwordless sudo for 15 minutes. Poll `sudo -n true` every few seconds for up to three minutes, then run the intended sudo command once the check passes. If the prompt cannot open or the check still fails, stop and tell me. Never ask me to type my sudo password in chat or edit `/etc/sudoers` yourself.
