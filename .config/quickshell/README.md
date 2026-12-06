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
- **Update → Caelestia** tests any missing official release in a temporary
  checkout and prints the conflicting files if Git cannot merge it. It runs
  the local Arch build, formatting, and QML and C++ lint checks before pushing
  a clean merge to `origin/daily`. QML warnings are compared with the current
  fork using the same installed toolchain, and a new warning stops the sync.
  Pushing requires GitHub write access.
- After the release check and any sync, the menu calls the official
  `caelestia update --noconfirm` for packages and Caelestia dotfiles, then builds
  and restarts the local shell. Sudo can still ask for your password.

The empty `~/.config/caelestia/menu/menu.jsonc` lets the fork supply the menu and
actions.
