# Shell setup

## Daily fork

`~/Projects/caelestia-shell` fetches `RG-IL/shell:daily`. Your upstream sync
automation is responsible for updating that branch. The Quickshell config
link points to the active build. Each build
contains matching shell files and native QML modules.

`setup.sh` clones `daily`, prepares the first build, and sets the startup link.
On an existing installation, preparing a build leaves the startup link in place.

- `caelestia-shell-update` checks the latest official stable release and
  waits for its commit to reach `origin/daily`. It builds the fork revision
  in a separate directory once the release is available. If the active or
  prepared build already includes that release, it reuses the existing build.
- A local `local/stable-launcher` branch takes precedence on machines that
  have it. When upstream publishes a new stable release, the updater applies
  the existing launcher changes directly to that release, builds it, and
  checks startup. It advances the local branch after validation. If the
  launcher changes conflict or validation fails, the current build stays active.
- **Update → Caelestia** also runs the official
  `caelestia update --noconfirm` for packages and Caelestia dotfiles, then
  prepares a local build. The full shell must start and answer IPC in an
  isolated Wayland session before the build is staged. This check uses
  `labwc` and `bubblewrap` with a temporary configuration.
- When installed packages change, the updater repeats the startup check on
  the existing build for that release. Run `caelestia-shell-update --rebuild`
  if that build needs recompilation.
- Review the output and press Ctrl+Super+Alt+R or run `caelestia-shell-pr` to
  activate and restart. Run `caelestia-shell-pr --rollback` to return to the
  previous build. System package changes apply independently and may require
  sudo authentication.

The empty `~/.config/caelestia/menu/menu.jsonc` lets the fork supply the menu and
actions.
