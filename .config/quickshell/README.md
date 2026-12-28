# Caelestia Shell

## Edit your launcher

- Edit `~/.config/caelestia/menu/menu.jsonc` to add, change, or hide menu entries. The menu reloads it on save. Use `"enabled": false` to hide a built-in entry. Put executable menu helpers in `~/.config/caelestia/menu/bin/`.
- Edit the `launcher` section of `~/.config/caelestia/shell.json` for preferences such as the default view, prefixes, and hidden apps.
- For QML or JavaScript changes, copy the file you want to edit from `~/.config/quickshell/caelestia/` to `~/.config/caelestia/shell-overrides/`, keeping its relative path. Run `caelestia-shell-update --apply-overrides` to test and prepare the changes against the installed native modules. Delete an override file and run the same command to restore the bundled file. The updater also applies these overrides to new builds.

## Update and restart

Push launcher code changes to `daily` on `RG-IL/shell`. **Update → Caelestia** runs `paru -Syu --noconfirm` for system and AUR packages. Stow owns the desktop configs, so this skips the official dots migration and its required compositor selection. It also fetches published daily and compares it with the active build. A newer descendant can be installed even when the official release is unchanged. Existing interface-only edits can reuse native modules. Changes to root Markdown files, docs, tests and GitHub workflows do not trigger recompilation, even alongside supported interface edits. Native changes trigger a build. Local uncommitted work is never published by this check. A manual prepared build or rollback takes priority.

Use `caelestia-shell-update --daily` to stage published daily without a package upgrade, including a deliberate retry after rollback. Use `caelestia-shell-pr --preview-cleanup` to list unreferenced builds. Successful activation cleans those builds while retaining the active, previous and prepared releases and their bases.

The menu and interactive Zsh `caelestia update` skip Paru’s development lookup for quickshell-git during routine upgrades. New stable shell releases keep the full lookup in the menu. After Paru upgrades packages, `setup/caelestia-update/paru` checks Quickshell against the loaded Qt version. If the check fails, it rebuilds quickshell-git once and checks again. A failed repair stops the update before shell activation. Direct Paru and pacman commands bypass this wrapper.

The dashboard-baseline file records reviewed upstream originals. When a hash changes, reconcile the displayed diff with your override and update the baseline using the new original’s commit and SHA-256.

On a new stable release, the updater checks that official `main` contains the release and trial-merges that `main` commit into the fork's `daily`. If there are conflicts, it lists the files and sends a desktop notification. A clean merge is built and tested in an isolated Wayland session before the updater pushes it and activates the shell. Each build records the fork commit and the release that triggered it.

## One shell installation

The local `caelestia-shell-daily` Arch package provides the `caelestia-shell`
dependency for the official CLI. It owns only a version lookup helper and keeps
the fork's runtime dependencies installed. The actual shell and native modules
come from the versioned user build. Paru continues to upgrade `caelestia-cli`
and `quickshell-git` normally under the update policy above.

On a fresh machine, setup installs the provider and packages directly,
initializes a missing colour scheme and lets Stow deploy the desktop. On an existing machine, it checks the fork before replacing the
stock package. Run `~/dotfiles/setup/caelestia-shell-daily/install` to migrate
a machine that already has a working fork. Pacman may ask to remove the
conflicting stock package in the same transaction. The installer backs up
the CLI state before changing its package mapping.

When upstream adds a runtime dependency, update the provider's `PKGBUILD`,
increment `pkgrel` and rerun the installer. Use the fork's version helper or
`caelestia -v` for the shell version. The provider version tracks packaging only.

Fresh installs build the published `daily` branch from `setup.sh`. If the latest
stable release is still waiting to be merged, setup records the most recent
stable release already in `daily`. Setup installs the standard
`caelestia-cli` AUR package through Paru.

Press **Ctrl+Super+Alt+R** to activate manually prepared builds such as local
QML edits. Run `caelestia-shell-pr --rollback` to return to the previous build.
If a system package upgrade breaks the shell, `caelestia-shell-update --rebuild`
prepares a repair for manual activation.

New builds get an isolated startup test. A prepared build only needs another
test if its validation is missing or shell dependencies such as Quickshell,
Qt or native plugin libraries change. Unrelated application updates reuse
the existing result. A failed check leaves the
running shell in place. Run `~/dotfiles/setup/tests/run` to exercise setup,
update, recovery and launcher behavior without upgrading the machine.
Pass a shell checkout path as the first argument to test a different branch.


## Checking CLI upgrades

Run `bash setup/tests/cli-migration.sh` from the dotfiles checkout. The standard test suite also runs this check when local dots state and a cached checkout exist. To try a candidate before installation, set `CAELESTIA_TEST_CLI` to its absolute executable path. Its libraries must be available on the host.

The test runs offline in Bubblewrap with copied configuration and state, a local Git source, read-only package databases and a stand-in for Paru. It reports the known compositor rejection separately from the menu and Zsh checks. Unexpected CLI errors, changed configuration or state, and missed package upgrades fail the test.
