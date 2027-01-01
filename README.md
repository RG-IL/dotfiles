# Raphael's dotfiles

Personal Arch Linux and Hyprland configuration.

## Set up a new machine

After a minimal Arch install, sign in as your regular sudo-enabled user,
install Git, clone this repository, and run `bash setup.sh` in the checkout.
Setup backs up files that conflict with Stow under
`${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles-setup/`.

Setup offers Steam and matching Vulkan drivers, Cloudflare WARP, and enabling
the Tailscale and Proton VPN services. The Steam option enables Arch's multilib
repository. Setup installs [Wispr Flow Glow](.config/wispr-flow/README.md) and
opens the Qylock SDDM theme picker near the end.

Setup installs a Polkit rule so the account running setup can force suspend
without a password from an active local session. This applies to any app
running in that session, including Caelestia.

Displays use their preferred mode, automatic positioning and scale 1 by default.
HyprMod saves machine-specific overrides in `~/.config/hypr/hyprland-gui.lua`.
Git and Stow ignore this file. Back it up separately before reinstalling.

### First login

- Copy your wallpapers to `~/Pictures/Wallpapers` and choose one in Caelestia
  to generate your wallpaper colors.
- Sign in to Wispr Flow and set F6 as your dictation shortcut.
- Sign in to Codex to populate the dashboard. Authenticate Git for GitHub if
  this machine should publish merges to your Caelestia fork.
- Pair your devices in KDE Connect. Sign in to Steam and your VPN apps if you
  use them.

## Custom Caelestia launcher

My launcher changes and bundled menu live on the [`daily` branch of my Caelestia Shell fork](https://github.com/RG-IL/shell/tree/daily). These dotfiles set the default view, hold my personal menu overrides, and install the fork through [`setup.sh`](setup.sh).

- A searchable system menu with nested sections for apps, capture tools, appearance, settings, updates, and power actions.
- Searchable clipboard history with image previews and pinned entries.
- Searchable emoji, kaomoji, and symbol pickers with recently used items.

The system menu opens by default in this setup. Type `>` to switch to launcher actions. Edit [the personal menu file](.config/caelestia/menu/menu.jsonc) to add commands or override bundled entries.

**Update → Caelestia** checks for a new official stable release before syncing upstream into `daily`. It also checks for newer published `daily` commits on ordinary updates. The [shell setup guide](.config/quickshell/README.md) explains customization, conflict checks, activation, and rollback. The launcher is distributed under [the fork's GPLv3 license](https://github.com/RG-IL/shell/blob/daily/LICENSE).

## Caelestia bar icons

The workspace list, active window title and hover preview share [WindowLogo.qml](.config/caelestia/shell-overrides/components/WindowLogo.qml). New web apps use their installed shortcut icon automatically. Zen generates a separate window ID per profile, so the bar matches the site using the Hyprland tag or Zen's launch URL. If no matching launcher exists, the bar uses the window's desktop entry.

The [bar overrides](.config/caelestia/shell-overrides/modules/bar) adapt [Caelestia Shell](https://github.com/caelestia-dots/shell/tree/v2.7.0/modules/bar) under the [GNU General Public License, version 3](.config/caelestia/shell-overrides/LICENSE). Raphael Grumbach updated the workspace and both active window views on 2027-01-01 to share app logos.

## Caelestia Codex dashboard

The dashboard shows remaining Codex usage and reset times. It reads usage at runtime through the local Codex CLI for the current signed-in account.

- [`Dash.qml`](.config/caelestia/shell-overrides/modules/dashboard/Dash.qml) adapts the [upstream Caelestia dashboard](https://github.com/caelestia-dots/shell/blob/5cbf60e7c6dbdd2b94faa5444435b8d9cac7bd46/modules/dashboard/Dash.qml). Raphael Grumbach modified it on 2026-12-08 to replace the compact weather panel with the Codex panel.
- [`CodexLimits.qml`](.config/caelestia/shell-overrides/modules/dashboard/dash/CodexLimits.qml) adds usage gauges for the five-hour and weekly windows. The gauge colors follow the active Caelestia scheme.
- [`CodexUsage.qml`](.config/caelestia/shell-overrides/services/CodexUsage.qml) adds the service that reads and refreshes those limits.

These three files are distributed under the [GNU General Public License, version 3](.config/caelestia/shell-overrides/LICENSE). That license applies to the Caelestia dashboard integration described here.

## Updates and tests

**Update → Caelestia** and interactive Zsh `caelestia update` both check
[Wispr Flow Glow](.config/wispr-flow/README.md) after successful package updates.
A change to either the vendor image or the local Glow code triggers repacking.
The menu also handles fork synchronization and shell validation.

Run `setup/tests/run` from this checkout to test setup, update dispatch,
deployment recovery and the launcher with local fixtures. The launcher tests
default to `~/Projects/caelestia-shell` and accept another checkout as an argument.
