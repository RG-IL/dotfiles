# Shell setup

## Daily fork

`~/.config/quickshell/caelestia` points to `~/Projects/caelestia-shell`, checked
out on `RG-IL/shell:daily`. Hyprland sets `QML2_IMPORT_PATH` and
`CAELESTIA_LIB_DIR` to load that checkout's built modules when it starts Caelestia.

`setup.sh` clones the current `daily` branch on a fresh machine, builds the
shell, and creates the symlink for the next login. With the dependencies
installed, run `caelestia-shell-update --setup` to repeat the build and link step.

- `caelestia-shell-update` checks the latest official Shell release. If the
  release commit is in `origin/daily`, it fast-forwards the fork checkout.
  While the release is waiting for a sync, it rebuilds the current checkout.
- **Update → Caelestia** runs the same check and calls the official
  `caelestia update --noconfirm` for packages and Caelestia dotfiles. The
  updater restarts the shell after the fork build. Sudo can still ask for
  your password.

The fork sync should merge the official release commit into `daily` and push
the branch with the release commit in its history.

The empty `~/.config/caelestia/menu/menu.jsonc` lets the fork supply the menu and
actions.
