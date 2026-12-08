# Raphael's dotfiles

Personal Arch Linux and Hyprland configuration. The [Caelestia Shell setup guide](.config/quickshell/README.md) covers shell customization and updates.

## Caelestia Codex dashboard

The dashboard shows remaining Codex usage and reset times. It reads usage at runtime through the local Codex CLI for the current signed-in account.

- [`Dash.qml`](.config/caelestia/shell-overrides/modules/dashboard/Dash.qml) adapts the [upstream Caelestia dashboard](https://github.com/caelestia-dots/shell/blob/5cbf60e7c6dbdd2b94faa5444435b8d9cac7bd46/modules/dashboard/Dash.qml). Raphael Grumbach modified it on 2026-12-08 to replace the compact weather panel with the Codex panel.
- [`CodexLimits.qml`](.config/caelestia/shell-overrides/modules/dashboard/dash/CodexLimits.qml) adds usage gauges for the five-hour and weekly windows. The gauge colors follow the active Caelestia scheme.
- [`CodexUsage.qml`](.config/caelestia/shell-overrides/services/CodexUsage.qml) adds the service that reads and refreshes those limits.

These three files are distributed under the [GNU General Public License, version 3](.config/caelestia/shell-overrides/LICENSE). That license applies to the Caelestia dashboard integration described here.
