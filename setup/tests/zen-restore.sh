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
# Simulate an opt-in upgrade from the pre-taskbar-tabs templates.
mkdir ../source
cp ../zen-youtube.{cfg,js} ../restore "$src/caelestia-zen.hook" ../source/
sed -e 's|^root=.*|root=$PWD|' -e 's|^dest=.*|dest=$PWD/..|' \
    -e 's|command -v zen-browser|true|' -e 's|sudo ||g' \
    -e 's|/etc/pacman.d/hooks/|../|' "$src/install" > ../source/install
echo legacy > ../zen-youtube.cfg
sed -i '/browser.taskbarTabs.enabled/d' ../zen-youtube.js
cp ../zen-youtube.cfg .
cp ../zen-youtube.js defaults/pref/
bash ../source/install
cmp zen-youtube.cfg "$src/zen-youtube.cfg"
cmp defaults/pref/zen-youtube.js "$src/zen-youtube.js"
cp ../previous/zen-youtube.js defaults/pref/
echo custom > zen-youtube.cfg
bash ../restore
grep -qx custom zen-youtube.cfg
cmp defaults/pref/zen-youtube.js ../previous/zen-youtube.js
rm zen-youtube.cfg
echo 'pref("general.config.filename", "other.cfg");' > defaults/pref/other.js
bash ../restore
[[ ! -e zen-youtube.cfg ]]
