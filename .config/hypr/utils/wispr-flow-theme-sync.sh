#!/bin/sh
# Translate the Caelestia palette for the bundled Wispr Flow renderer.

scheme="$HOME/.config/hypr/scheme/current.lua"
theme="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/current/theme/colors.toml"

[ -f "$scheme" ] || exit 0

colour() { grep -oP "^[[:space:]]*$1[[:space:]]*=[[:space:]]*\"\K[0-9a-fA-F]{6}" "$scheme" || true; }

accent=$(colour primary) || exit 0
[ -n "$accent" ] || exit 0

mkdir -p "$(dirname "$theme")"
{
    echo "accent = \"#$accent\""
    bg=$(colour background)
    [ -n "$bg" ] && echo "background = \"#$bg\""
    fg=$(colour onSurface)
    [ -n "$fg" ] && echo "foreground = \"#$fg\""
} > "$theme"
