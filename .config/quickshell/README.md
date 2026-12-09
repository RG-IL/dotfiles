# Caelestia Shell

## Edit your launcher

- Edit `~/.config/caelestia/menu/menu.jsonc` to add, change, or hide menu entries. The menu reloads it on save. Use `"enabled": false` to hide a built-in entry. Put executable menu helpers in `~/.config/caelestia/menu/bin/`.
- Edit the `launcher` section of `~/.config/caelestia/shell.json` for preferences such as the default view, prefixes, and hidden apps.
- For QML or JavaScript changes, copy the file you want to edit from `~/.config/quickshell/caelestia/` to `~/.config/caelestia/shell-overrides/`, keeping its relative path. Run `caelestia-shell-update --apply-overrides` to test and prepare the changes against the installed native modules. Delete an override file and run the same command to restore the bundled file. The updater also applies these overrides to new builds.

## Update and restart

Push launcher code changes to `daily` on `RG-IL/shell`. **Update → Caelestia** runs `caelestia update --noconfirm` for packages and dotfiles. It syncs the fork only when Caelestia publishes a new stable release.

On a new stable release, the updater checks that official `main` contains the release and trial-merges that `main` commit into the fork's `daily`. If there are conflicts, it lists the files and sends a desktop notification. A clean merge is built and tested in an isolated Wayland session before the updater pushes it and activates the shell. Each build records the fork commit and the release that triggered it.

Fresh installs build the published `daily` branch from `setup.sh`. If the latest
stable release is still waiting to be merged, setup records the most recent
stable release already in `daily`. Setup uses the pinned CLI with video
wallpaper support when the installed CLI is older. The local package uses the
normal `caelestia-cli` name so a newer stable Arch package can replace it.

Press **Ctrl+Super+Alt+R** to activate manually prepared builds such as local
QML edits. Run `caelestia-shell-pr --rollback` to return to the previous build.
If a system package upgrade breaks the shell, `caelestia-shell-update --rebuild`
prepares a repair for manual activation.
