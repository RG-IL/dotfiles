#!/bin/sh
# Translate the Caelestia palette for the bundled Wispr Flow renderer.
set -e

scheme="$HOME/.config/hypr/scheme/current.lua"
theme="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/current/theme/colors.toml"

[ -f "$scheme" ] || exit 0

colour() { grep -oP "^[[:space:]]*$1[[:space:]]*=[[:space:]]*\"\K[0-9a-fA-F]{6}" "$scheme" || true; }

accent=$(colour primary) || exit 0
[ -n "$accent" ] || exit 0

mkdir -p "$(dirname "$theme")"
temp=$(mktemp "${theme}.XXXXXX")
trap 'rm -f -- "$temp"' EXIT
trap 'exit 1' HUP INT TERM
{
    echo "accent = \"#$accent\""
    bg=$(colour background)
    if [ -n "$bg" ]; then echo "background = \"#$bg\""; fi
    fg=$(colour onSurface)
    if [ -n "$fg" ]; then echo "foreground = \"#$fg\""; fi
} > "$temp"
mv -fT -- "$temp" "$theme"
