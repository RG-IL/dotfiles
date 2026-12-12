alias cd="z"
alias n="nvim"
alias oc='opencode'
alias ocf='OPENCODE_CONFIG=~/.config/opencode/opencode-full.jsonc opencode '
alias cat="bat"

# Keep plain CLI updates interactive. The menu runs the same Glow check
# from its own non-interactive updater, outside this Zsh function.
caelestia() {
    command caelestia "$@" || return $?
    if [[ ${1:-} == update && " $* " != *" --help "* && " $* " != *" -h "* &&
          -f ${XDG_DATA_HOME:-$HOME/.local/share}/wispr-flow/Wispr-Flow-Edge-Glow.AppImage ]]; then
        local updater="$HOME/.local/bin/caelestia-shell-update"
        python3 "${updater:A:h}/../../setup/wispr-flow.py"
    fi
}
