#!/usr/bin/env bash
set -euo pipefail
src=$(cd "$(dirname "$0")/../zen" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/browser/defaults/pref"
cp "$src"/zen-youtube.{cfg,js} "$tmp/"
sed -e 's|^root=.*|root=$(dirname "$0")/browser|' -e 's/-o root -g root //g' "$src/restore" > "$tmp/restore"
cd "$tmp/browser"
printf 'Name=Zen\nVersion=99.0\n' > application.ini
bash ../restore
rm zen-youtube.cfg
bash ../restore
cmp zen-youtube.cfg ../zen-youtube.cfg
cmp defaults/pref/zen-youtube.js ../zen-youtube.js
echo custom > zen-youtube.cfg
bash ../restore
grep -qx custom zen-youtube.cfg
rm zen-youtube.cfg
echo 'pref("general.config.filename", "other.cfg");' > defaults/pref/other.js
bash ../restore
[[ ! -e zen-youtube.cfg ]]
