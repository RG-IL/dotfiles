# Shell setup

## Daily fork

`~/.config/quickshell/caelestia` points to `~/Projects/caelestia-shell`, checked
out on `RG-IL/shell:daily`. Hyprland sets `QML2_IMPORT_PATH` and
`CAELESTIA_LIB_DIR` to load that checkout's built modules when it starts Caelestia.

`setup.sh` clones the current `daily` branch on a fresh machine, builds the
shell, and creates the symlink for the next login. With the dependencies
installed, run `caelestia-shell-update --setup` to repeat the build and link step.

- `caelestia-shell-update` fetches the fork, fast-forwards the checkout, builds,
  and restarts the shell.
- **Update → Caelestia** runs `caelestia-shell-update --noconfirm` in a terminal.
  This also runs `paru -Syu --noconfirm` before rebuilding. Sudo can still ask
  for your password.

The empty `~/.config/caelestia/menu/menu.jsonc` lets the fork supply the menu and
actions.
