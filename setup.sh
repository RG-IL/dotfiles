#!/usr/bin/env bash
set -Eeuo pipefail

trap 'printf "Setup stopped at line %s. Fix the error and run setup.sh again.\n" "$LINENO" >&2' ERR

dotfiles_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 1
state_home=${XDG_STATE_HOME:-$HOME/.local/state}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

ask() {
    local answer
    read -rp "$1 [y/N] " answer && [[ "$answer" =~ ^[Yy]$ ]]
}

enable_multilib() {
    if ! pacman-conf --repo-list | grep -Fx multilib >/dev/null; then
        cp /etc/pacman.conf "$work/pacman.conf"
        printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' >> "$work/pacman.conf"
        pacman-conf --config "$work/pacman.conf" --repo-list | grep -Fx multilib >/dev/null
        sudo install -m 644 --backup=numbered "$work/pacman.conf" /etc/pacman.conf
    fi
}

install_gaming() {
    local vendors
    local -a drivers=()
    sudo pacman -S --needed --noconfirm pciutils
    vendors=$(lspci -Dn | awk '$2 ~ /^03/ {print substr($3, 1, 4)}')
    if grep -Fxq 1002 <<< "$vendors"; then
        drivers+=(vulkan-radeon lib32-vulkan-radeon)
    fi
    if grep -Fxq 8086 <<< "$vendors"; then
        drivers+=(vulkan-intel lib32-vulkan-intel)
    fi
    if grep -Fxq 10de <<< "$vendors" && pacman -Q nvidia-utils >/dev/null 2>&1; then
        drivers+=(lib32-nvidia-utils)
    fi
    if (( ${#drivers[@]} == 0 )); then
        printf '%s\n' 'No supported Vulkan driver detected. Select the appropriate driver when pacman asks.'
        sudo pacman -S --needed steam
    else
        sudo pacman -S --needed steam "${drivers[@]}"
    fi
}

install_compatible_cli() {
    local installed bootstrap
    read -r _ installed < <(pacman -Q caelestia-cli)
    bootstrap=$(cd "$dotfiles_dir/setup/caelestia-cli" && makepkg --printsrcinfo |
        awk '$1 == "pkgver" {version = $3} $1 == "pkgrel" {print version "-" $3}')
    if (( $(vercmp "$installed" "$bootstrap") < 0 )); then
        mkdir "$work/caelestia-cli"
        cp "$dotfiles_dir/setup/caelestia-cli/PKGBUILD" "$work/caelestia-cli/"
        (
            cd "$work/caelestia-cli"
            PACMAN_AUTH=sudo makepkg --syncdeps --install --noconfirm
        )
    fi
}

# Keep an AppImage path valid when setup moves into the home directory.
if [[ -n "${WISPR_FLOW_APPIMAGE:-}" ]]; then
    WISPR_FLOW_APPIMAGE=$(realpath -e -- "$WISPR_FLOW_APPIMAGE") || exit 1
fi

gaming=false
if ask "Install Steam and gaming support?"; then
    gaming=true
    enable_multilib
fi
sudo pacman -Syu --needed --noconfirm stow base-devel rustup

# CPU vendor-specific: microcode + VA-API video driver
if grep -qm1 "AuthenticAMD" /proc/cpuinfo; then
    echo "AMD CPU detected"
    sudo pacman -S --needed --noconfirm amd-ucode libva-mesa-driver
elif grep -qm1 "GenuineIntel" /proc/cpuinfo; then
    echo "Intel CPU detected"
    sudo pacman -S --needed --noconfirm intel-ucode intel-media-driver
fi

if ! command -v paru >/dev/null; then
    git clone https://aur.archlinux.org/paru.git "$work/paru"
    rustup default stable
    export PATH="$HOME/.cargo/bin:$PATH"
    (
        cd "$work/paru"
        PACMAN_AUTH=sudo makepkg -si
    )
fi
if ! pacman -Q caelestia-cli >/dev/null 2>&1; then
    paru -S --needed caelestia-cli
fi
if [[ ! -s "$state_home/caelestia/dots-state.json" ]]; then
    "$dotfiles_dir/setup/caelestia-shell-daily/install"
    # The fork is built after Stow. Defer the install hook's first launch to login.
    mkdir "$work/bootstrap"
    cat > "$work/bootstrap/caelestia" <<'HOOK'
#!/usr/bin/env bash
if [[ $1 == shell && $2 == -d ]]; then exit 0; fi
exec "$CAELESTIA_OFFICIAL_CLI" "$@"
HOOK
    chmod +x "$work/bootstrap/caelestia"
    CAELESTIA_OFFICIAL_CLI="$(type -P caelestia)" CAELESTIA_PARU="$(type -P paru)" \
        PATH="$work/bootstrap:$dotfiles_dir/setup/caelestia-update:$PATH" \
        caelestia install --aur-helper paru --disable-components micro,firefox,fish,foot,starship,hypr,fastfetch,btop
fi
sudo pacman -S --needed - <"$dotfiles_dir/packages.txt"
paru -S --needed - <"$dotfiles_dir/aur-packages.txt"
if [[ "$gaming" == true ]]; then
    install_gaming
fi
install_compatible_cli
if ask "Install the optional Zen web-app hook? This runs privileged browser AutoConfig JavaScript for all profiles and disables its script sandbox."; then
    "$dotfiles_dir/setup/zen/install"
fi
python3 "$dotfiles_dir/setup/own-configs.py"
python3 "$dotfiles_dir/setup/stow-dotfiles.py" "$dotfiles_dir" "$HOME" "$state_home/dotfiles-setup"
"$dotfiles_dir/setup/link-tools"
"$HOME/.local/bin/caelestia-shell-update" --setup
# On an existing system, keep the stock files until the fork passes startup.
"$dotfiles_dir/setup/caelestia-shell-daily/install"

# Timezone: Israel. Hardware clock stays UTC, NTP keeps time accurate.
sudo timedatectl set-timezone Asia/Jerusalem

# regulatory.db for WiFi country rules; Bluetooth also wants it present at boot
sudo pacman -S --needed --noconfirm wireless-regdb

sudo systemctl enable --now bluetooth
sudo systemctl enable --now NetworkManager
sudo usermod --shell "$(command -v zsh)" "$(id -un)"
sudo usermod -aG input "$(id -un)"
sudo mkdir -p /etc/keyd
sudo tee /etc/keyd/default.conf <<'EOF'
[ids]
*

[main]
capslock = overload(capsmod,esc)

[capsmod:C-A-S]
EOF

sudo systemctl enable --now keyd
systemctl --user daemon-reload
systemctl --user enable ydotool.service kdeconnect.service

# Swap: keep whatever archinstall created; if none, fall back to zram
if ! swapon --show=NAME --noheadings 2>/dev/null | grep -q .; then
    sudo tee /etc/systemd/zram-generator.conf >/dev/null <<'EOF'
[zram]
zram-size = ram / 2
EOF
fi

# Weekly SSD TRIM
sudo systemctl enable --now fstrim.timer

# Cloudflare WARP - auto-enable on networks doing SSL interception.
# Optional: prompted, so home machines can skip it entirely.
if ask "Install and set up Cloudflare WARP?"; then
    paru -S --needed --noconfirm cloudflare-warp-bin
    sudo systemctl enable --now warp-svc
    sudo mkdir -p /etc/NetworkManager/dispatcher.d
    sudo tee /etc/NetworkManager/dispatcher.d/50-warp-autoconnect.sh <<'EOF'
#!/bin/bash

IFACE="$1"
ACTION="$2"
CONN="$CONNECTION_UUID"

WARP_NETWORKS=(
  "Dorit"
  "Dorit 1"
  "Pelech-Wifi"
  "Pelech-Wifi 1"
)

conn_name() {
  nmcli -t -f UUID,NAME connection show | awk -F: -v u="$1" '$1==u {print $2; exit}'
}

is_warp_network() {
  local name="$1"
  local n
  for n in "${WARP_NETWORKS[@]}"; do
    [[ "$name" == "$n" ]] && return 0
  done
  return 1
}

case "$ACTION" in
  up)
    NAME="$(conn_name "$CONN")"
    if is_warp_network "$NAME"; then
      warp-cli --accept-tos connect 2>/dev/null || true
    fi
    ;;
  down)
    NAME="$(conn_name "$CONN")"
    if is_warp_network "$NAME"; then
      warp-cli --accept-tos disconnect 2>/dev/null || true
    fi
    ;;
esac
EOF
    sudo chmod +x /etc/NetworkManager/dispatcher.d/50-warp-autoconnect.sh
    if ! warp-cli --accept-tos registration show >/dev/null 2>&1; then
        warp-cli --accept-tos registration new
    else
        echo "WARP already registered, skipping."
    fi
fi

# Preserve the previous answer on a repeated setup.
if systemctl is-enabled --quiet tailscaled.service || ask "Enable Tailscale and its tray icon?"; then
    sudo systemctl enable --now tailscaled.service
    systemctl --user enable tailscale-systray.service
else
    systemctl --user disable --now tailscale-systray.service
fi
if ask "Enable the Proton VPN service?"; then
    sudo systemctl enable --now proton.VPN.service
fi

if ! command -v kdeconnect-cli >/dev/null; then
    sudo pacman -S --needed --noconfirm kdeconnect
fi

# Build and install Wispr Flow Glow unless a custom AppImage was supplied.
"$HOME/.local/bin/install-wispr-flow-glow" ${WISPR_FLOW_APPIMAGE:+"$WISPR_FLOW_APPIMAGE"} || exit 1
git clone https://github.com/Darkkal44/qylock "$work/qylock"
bash "$work/qylock/sddm.sh"
sudo systemctl enable sddm
reboot
