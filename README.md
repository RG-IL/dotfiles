# Raphael's dotfiles

Personal Arch Linux and Hyprland configuration.

## Custom Caelestia launcher

My launcher changes and bundled menu live on the [`daily` branch of my Caelestia Shell fork](https://github.com/RG-IL/shell/tree/daily). These dotfiles set the default view, hold my personal menu overrides, and install the fork through [`setup.sh`](setup.sh).

- A searchable system menu with nested sections for apps, capture tools, appearance, settings, updates, and power actions.
- Searchable clipboard history with image previews and pinned entries.
- Searchable emoji, kaomoji, and symbol pickers with recently used items.

The system menu opens by default in this setup. Type `>` to switch to launcher actions. Edit [the personal menu file](.config/caelestia/menu/menu.jsonc) to add commands or override bundled entries.

**Update → Caelestia** checks for a new official stable release before syncing upstream into `daily`. The [shell setup guide](.config/quickshell/README.md) explains customization, conflict checks, activation, and rollback. The launcher is distributed under [the fork's GPLv3 license](https://github.com/RG-IL/shell/blob/daily/LICENSE).

## Caelestia Codex dashboard

The dashboard shows remaining Codex usage and reset times. It reads usage at runtime through the local Codex CLI for the current signed-in account.

- [`Dash.qml`](.config/caelestia/shell-overrides/modules/dashboard/Dash.qml) adapts the [upstream Caelestia dashboard](https://github.com/caelestia-dots/shell/blob/5cbf60e7c6dbdd2b94faa5444435b8d9cac7bd46/modules/dashboard/Dash.qml). Raphael Grumbach modified it on 2026-12-08 to replace the compact weather panel with the Codex panel.
- [`CodexLimits.qml`](.config/caelestia/shell-overrides/modules/dashboard/dash/CodexLimits.qml) adds usage gauges for the five-hour and weekly windows. The gauge colors follow the active Caelestia scheme.
- [`CodexUsage.qml`](.config/caelestia/shell-overrides/services/CodexUsage.qml) adds the service that reads and refreshes those limits.

These three files are distributed under the [GNU General Public License, version 3](.config/caelestia/shell-overrides/LICENSE). That license applies to the Caelestia dashboard integration described here.
