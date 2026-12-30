---
name: caelestia-shell
description: Customize, troubleshoot, or update Raphael's Caelestia Shell (also called Celestia) on Arch Linux and Hyprland. Use for launcher and menu changes, clipboard or picker behavior, shell settings, bars, monitor overrides, shortcuts, QML, and fork builds or deployment.
---

# Customize Caelestia Shell

## Apply local changes automatically

Raphael wants every requested change to his local Caelestia Shell or launcher applied and verified in the same task. After focused tests pass, activate the changes without asking for confirmation or handing him commands to run. Follow any explicit request to defer activation or limit work to a review, test, or separate PR.

- For added, edited, or removed shell overrides, run `caelestia-shell-update --apply-overrides`. After successful staging, activate the validated candidate with `caelestia-shell-pr`. Verify the active files, shell IPC, and affected behavior.
- For settings and helpers that reload automatically, verify the live change. For Hyprland bindings, validate the configuration, run `hyprctl reload` when needed, and confirm the binding with `hyprctl binds -j`.
- For local shell source changes, build and validate the intended revision before activation. Preserve unrelated prepared work. If validation fails, leave the running shell intact, fix the issue and retry. Keep verbose logs in a temporary file and report the outcome or any unresolved blocker.

This standing permission covers the local build, deployment, reload, and restart needed for the requested changes. Package upgrades, upstream updates, commits, and pushes require separate authorization.

## Verify changes with Computer Use

Raphael authorizes routine hands-on testing of his Caelestia desktop without asking again. After applying each user-facing change, use Computer Use on the desktop running the changed shell. If that tool is unavailable or controls a different machine, use local Hyprland and Wayland tools such as `hyprctl`, `ydotool`, and `grim`. Check the focused output, scale, and target before sending input. Capture only the relevant area and inspect the result.

Exercise the changed behavior through its actual controls. For a shortcut, press the key combination and verify both opening and closing. For a visual change, inspect the rendered layout. For a bug fix, repeat the reported sequence. Use disposable data for destructive flows. Preserve existing work, stop sending input if focus changes unexpectedly, and close any test UI you opened.

Use focused automated checks for underlying logic. If desktop access is unavailable, run the checks that are possible and state which interactions remain unverified. Report what you actually tested.

## Find the right copy

- Personal settings and update scripts are versioned in `~/dotfiles`. Their live counterparts are under `~/.config` and `~/.local/bin`. Some live settings are regular files, so compare them with the tracked copies before editing. Preserve any local differences and apply the requested change to both when it should take effect on this machine and survive a fresh setup.
- Shell source lives in `~/Projects/caelestia-shell`. The fork is `RG-IL/shell`, and `origin/daily` is the source branch for Raphael's builds. Upstream is `caelestia-dots/shell`. Check the working branch and status before editing source.
- `~/.config/quickshell/caelestia` points to the active, versioned build under `~/.local/share/caelestia/shell/releases/`. Use `readlink -e ~/.config/quickshell/caelestia` and `cat ~/.config/quickshell/caelestia/.revision` to identify what is running. Use the active build to inspect current behavior, and make changes in the appropriate source or override directory below. Keep installed build files read-only during customization.

## Choose where to edit

Follow Raphael's explicit placement instructions first. Otherwise check where the feature is maintained and follow the existing pattern. Put reusable shell features, launcher behavior, and fixes in the fork's `daily` branch even when they only change QML. Keep personal preferences, key combinations, and machine-specific customizations in dotfiles. Split a change across both when each has a clear role.

If the best location is unclear after checking both, or both options fit equally well, ask Raphael which he prefers before editing. Briefly explain the tradeoff. Keep changes out of upstream and PR branches unless explicitly requested.

Quick Chat is an example. Its UI and session service live under `modules/launcher/` on `daily`, the global shortcut handler in `daemons/Shortcuts.qml`, and the menu entry and OpenCode helper under `assets/menu/`. Its Super+Space binding belongs in dotfiles. Forward user messages to OpenCode without adding instructions.

| Change | Live path or source |
| --- | --- |
| Personal menu entries, icons, labels, and commands | `~/.config/caelestia/menu/menu.jsonc` |
| Personal menu helper scripts | `~/.config/caelestia/menu/bin/` |
| Launcher preferences, bar, appearance, and other shell settings | `~/.config/caelestia/shell.json`. Verify keys and accepted values in `plugin/src/Caelestia/Config/` or the README at the relevant shell revision. |
| Per-monitor settings | `~/.config/caelestia/monitors/<output>/shell.json`. List output names with `hyprctl monitors -j` and check whether the setting supports a monitor override. |
| Caelestia CLI settings | `~/.config/caelestia/cli.json` |
| Hyprland keyboard shortcuts, startup, and window or layer rules | `~/dotfiles/.config/hypr/hyprland/`. Check shortcut values in `~/dotfiles/.config/hypr/variables.lua` and their use in `keybinds.lua`. For startup and rules check `execs.lua` or `rules.lua`. Verify active shortcuts with `hyprctl binds -j`. |
| Personal changes to the shell's QML or JavaScript | `~/.config/caelestia/shell-overrides/`, described below. |
| Shared shell behavior, bundled defaults, or native plugins | Work on `daily` in `~/Projects/caelestia-shell`. Menu defaults and bundled helpers are in `assets/menu/`. Launcher code is in `modules/launcher/`, and native settings and services are in `plugin/src/Caelestia/`. |
| Update, activation, or first install | `~/dotfiles/.local/bin/caelestia-shell-update`, `caelestia-shell-deployment.bash`, `caelestia-shell-pr`, and `~/dotfiles/setup.sh`. The current deployment guide is `~/dotfiles/.config/quickshell/README.md`. |

The personal menu file merges over the bundled `assets/menu/menu.jsonc` and reloads on save. Use the same dotted ID to change fields, a new dotted ID to add a row, and `"enabled": false` to hide a built-in row. Inspect `assets/menu/menu.jsonc` in the active build for current IDs and `modules/launcher/services/MenuModel.js` for merge rules. Executable helpers in the personal menu bin take precedence over bundled helpers. Use `menu-term` for commands that need a terminal. `>` opens launcher actions, while the system menu has its own configurable prefix and default view in `launcher.menu`.

When settings and behavior disagree, compare the installed QML with the matching source revision and the tracked overrides. Removing an override from dotfiles leaves the installed copy in place until a build without it is activated. Treat dotfiles as the source of personal customizations. Never restore a removed override or shortcut from a running build or Git history without confirming intent.

The bundled audio visualiser runs in the desktop background. With `background.visualiser.enabled` on, `autoHide` hides it when tiled windows are present. Disabling auto-hide keeps it behind windows. Test on an empty workspace during playback. If the bars are too thin, check `centerGap` and `spacing` against `services.visualiserBars` per side.

For a personal QML override, copy the relevant file from the build you intend to customize into `shell-overrides/`, preserving its relative path. The updater accepts `shell.qml` and `.qml`, `.js`, or `.mjs` files under `components/`, `daemons/`, `modules/`, `services/`, and `utils/`. `caelestia-shell-update --apply-overrides` uses a prepared build when available, otherwise the active build. Check for an existing prepared build before choosing the source file. The command tests and stages the result using the existing native modules. New release builds apply these overrides again.

Caelestia's wallpaper-driven palette takes precedence over `favorite-theme` for shell visuals. Bind colors to the same `Colours.palette` roles as neighboring components, such as `m3surface` for surfaces and `m3onSurface` for text. Keep these bindings live so customized objects follow wallpaper and scheme changes with the rest of the shell. Verify that behavior when testing a visual change.

## Update and activation

- **Update → Caelestia** calls `~/.local/bin/caelestia-shell-update --noconfirm`. With the same official stable release, it runs `caelestia update --noconfirm` for packages and Caelestia dotfiles. It also checks published daily against the active build. A newer descendant can be installed without an upstream release. Only merging official main waits for a new stable release. Raphael can use `caelestia-shell-update --daily` to stage published daily manually, including a deliberate retry after rollback. Review changed upstream dashboard originals against shell-overrides/dashboard-baseline before updating the recorded hashes.
- When upstream publishes a new stable release, the updater checks that the exact release commit is in official `main`. It trial-merges the current `main` tip into `origin/daily`, so the resulting fork build can include commits after the release tag. A conflict lists the files and sends a notification. On a clean merge, the updater builds as needed, verifies startup in an isolated Wayland session, pushes the merge, and activates the validated build. The existing shell remains available if the check fails.
- Keep custom source commits on `daily` and push them when authorized. The updater merges into the published `origin/daily` history. Keep force pushes, upstream pushes, and PR work outside routine personal updates.
- A manually prepared build, including a local QML override or a repair from `caelestia-shell-update --rebuild`, activates with **Ctrl+Super+Alt+R** or `caelestia-shell-pr`. `caelestia-shell-pr --rollback` returns to the previous installed build. `--start` starts the active build and is used by Hyprland at login. `setup.sh` prepares the first build on a fresh install.

Validate the smallest affected surface. Use strict JSON checks for `shell.json` and `cli.json`, the menu parser for JSONC, and `bash -n` for Bash helpers. `qs -c caelestia ipc show` lists the active shell's IPC commands.

## Keep launcher interactions inside the launcher

Raphael prefers confirmations, blocker lists, choices and errors for launcher actions in the launcher itself. Reuse the existing menu rows, palette, spacing, installed application icons and keyboard navigation. Prefer compact inline prompts like Quick Chat and the picker hints. For power blockers, slide the query bar down and fade it away as the list changes. Clear the field immediately on selection. Back returns to the same menu with an empty query. Show the app, reason and a single Enter hint without accept/decline rows. Use the same ContentList states and animated transitions as the clipboard and emoji pickers instead of replacing the launcher. Backspace returns to the previous view and Escape closes. Prevent a held Enter from confirming a new prompt. Avoid separate Zenity dialogs or terminal windows for these interactions unless explicitly requested. Check related bar, tray and launcher entry points for shared behavior. Test the rendered prompt, keyboard and pointer paths with destructive operations mocked.

## Keep personal setup separate from shared launcher changes

- Work on reusable launcher behavior in the daily checkout. Use `modules/launcher/services/MenuModel.js` for menu merging, search, conditions and Apps mapping, `ClipboardModel.js` for history ordering, selection and preview policy, and `PickerLayout.js` for picker rows. Keep asynchronous actions in the services. Preserve explicit consent for remote image requests and validate generated desktop entries with the bundled helpers.
- If asked to update upstream PR #2359, check the remote branch and use a separate checkout of `feat/launcher-menu`. Port only applicable launcher code, helpers and tests. Keep package management in `assets/menu/bin/menu-pkg` with yay or paru for AUR installs and pacman for removals. Leave passwordless sudo, network tests, Wi-Fi QR codes, reminders, the custom keybinding parser and web app installers out of the PR. Keep the PR's stock `caelestia update` command. Keep the fork updater, dashboard overrides, personal commands and Glow integration in dotfiles.
- Stow owns Hyprland, fastfetch and btop. `setup/own-configs.py` backs up existing CLI ownership before migration. Preserve local monitor choices. Tailscale daemon and tray share one setup choice. Avoid tracking systemd enablement links or credentials.
- The menu runs `setup/wispr-flow.py` after successful package updates. Interactive Zsh runs it after a successful plain Caelestia update. Keep one Glow AppImage, no independent timer. Its update identity includes the vendor digest and local bridge, meter and bus files. Use `caelestia-shell-update --rollback-wispr` for explicit recovery.
- Use the local `setup/caelestia-shell-daily` Arch provider for the fork. It owns the CLI version helper and depends on the runtime packages. Setup installs the standard CLI with `paru -S --needed caelestia-cli`. Stow owns the desktop. Do not run the CLI dots installer for setup. CLI 2 reads the active shell manifest via the XDG data link. Run `python3 setup/tests/cli-commands.py` with the shell running after changing CLI commands or shortcuts. Keep the stock shell off the fork installation. The Paru `NoWarn` entry only silences the missing AUR listing for the local provider. When runtime dependencies change, update the provider, bump its package release and verify the CLI package mapping and isolated startup.
- Keep `quickshell-git` on the unmodified AUR recipe. The menu and interactive Zsh use `setup/caelestia-update/paru` to check `quickshell --private-check-compat` after package upgrades, before CLI hooks. Rebuild once on failure and recheck. Test both success and failure with `bash setup/tests/updates.sh` before changing this flow.
- Inspect `prepared`, `previous`, `.base-build`, `.local-changes` and the rollback marker before staging. A prepared build takes priority. Test new builds in isolation. Recheck a prepared build only for missing validation or changes to the runtime packages tracked by `shell_package_state`. Keep successful routine checks quiet. If validation fails, leave the running shell alone. Keep release selection, overlay copying, validation and publishing separate. Never use a live upgrade as a test.

## Regression checks

Run `~/dotfiles/setup/tests/run` after changes crossing setup, deployment and the launcher. Pass a checkout path to test the PR separately. The suite uses disposable homes, Git repositories and fake package and shell commands. For narrower edits run the relevant checks below.

- In dotfiles run `python3 setup/tests/setup.py` for Stow reruns, ownership and Glow rollback, `bash setup/tests/updates.sh` for interactive and menu update dispatch, and `bash setup/tests/deployment.sh` for release, conflict, stale build and recovery scenarios.
- In each affected shell checkout run `node --test tests/launcher.cjs` and `bash tests/launcher-helpers.sh`. Follow the checkout’s `.github/workflows/lint.yml` for QML. On revisions using Lexim, build native modules, generate tooling with offscreen Quickshell as in CI, then run `lexim check`. The legacy dotfiles helper `caelestia-shell-check` requires `scripts/qml-lint-conventions.py` and only works on revisions that include it. Compare unrelated warnings with the base revision.
- For a built candidate, source `~/dotfiles/.local/bin/caelestia-shell-deployment.bash` in Bash and use `check_shell_startup "$install_dir" "$log_file"` with the installed candidate and a private temporary log. This checks isolated Wayland startup and IPC. Separately verify Apps search, newest clipboard focus with pins, preview consent and empty picker layout in a live session when those behaviors are affected.
