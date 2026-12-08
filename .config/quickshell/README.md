# Shell setup

## Daily fork

`~/Projects/caelestia-shell` is the checkout of `RG-IL/shell:daily` used to sync
releases. The Quickshell config link points to the active build. Each build
contains matching shell files and native QML modules.

`setup.sh` clones `daily`, prepares the first build, and sets the startup link.
On an existing installation, preparing a build leaves the startup link in place.

- `caelestia-shell-update` checks the latest official Shell release and prepares
  the corresponding fork revision in a separate directory.
- **Update → Caelestia** tests any missing official release in a temporary
  checkout and prints the conflicting files if Git cannot merge it. It runs
  the local Arch build, formatting, and QML and C++ lint checks before pushing
  a clean merge to `origin/daily`. QML warnings are compared with the current
  fork using the same installed toolchain, and a new warning stops the sync.
  Pushing requires GitHub write access.
- After the release check and any sync, the menu runs the official
  `caelestia update --noconfirm` for packages and Caelestia dotfiles, then
  prepares a local build. The full shell must start and answer IPC in an
  isolated Wayland session before the build is staged. This check uses
  `labwc` and `bubblewrap` with a temporary configuration.
- Review the output and press Ctrl+Super+Alt+R or run `caelestia-shell-pr` to
  activate and restart. Run `caelestia-shell-pr --rollback` to return to the
  previous build. System package changes apply independently and may require
  sudo authentication.

The empty `~/.config/caelestia/menu/menu.jsonc` lets the fork supply the menu and
actions.
