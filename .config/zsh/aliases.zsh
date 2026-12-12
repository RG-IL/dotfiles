alias cd="z"
alias n="nvim"
alias oc='opencode'
alias ocf='OPENCODE_CONFIG=~/.config/opencode/opencode-full.jsonc opencode '
alias cat="bat"

# Check Quickshell before the CLI runs restart hooks. Preserve interactive prompts.
caelestia() {
    if [[ ${1:-} != update || " $* " == *" --help "* || " $* " == *" -h "* ]]; then
        command caelestia "$@"
        return $?
    fi
    local updater="$HOME/.local/bin/caelestia-shell-update"
    local setup_dir="${updater:A:h}/../../setup"
    if (( $+commands[paru] )); then
        local real_paru=$commands[paru]
        CAELESTIA_PARU="$real_paru" CAELESTIA_ROUTINE=1 PATH="$setup_dir/caelestia-update:$PATH" \
            command caelestia "$@" || return $?
    else
        command caelestia "$@" || return $?
    fi
    if [[ -f ${XDG_DATA_HOME:-$HOME/.local/share}/wispr-flow/Wispr-Flow-Edge-Glow.AppImage ]]; then
        python3 "$setup_dir/wispr-flow.py"
    fi
}
