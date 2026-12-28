alias cd="z"
alias n="nvim"
alias oc='opencode'
alias ocf='OPENCODE_CONFIG=~/.config/opencode/opencode-full.jsonc opencode '
alias cat="bat"

# Keep ordinary upgrades separate from the official dots installer.
caelestia() {
    if [[ ${1:-} != update || $# -gt 2 || ( $# -eq 2 && ${2:-} != --noconfirm ) ]]; then
        command caelestia "$@"
        return $?
    fi
    shift
    local updater="$HOME/.local/bin/caelestia-shell-update"
    local setup_dir="${updater:A:h}/../../setup"
    CAELESTIA_PARU="$commands[paru]" CAELESTIA_ROUTINE=1 \
        "$setup_dir/caelestia-update/paru" -Syu "$@" || return $?
    if [[ -f ${XDG_DATA_HOME:-$HOME/.local/share}/wispr-flow/Wispr-Flow-Edge-Glow.AppImage ]]; then
        python3 "$setup_dir/wispr-flow.py"
    fi
}
