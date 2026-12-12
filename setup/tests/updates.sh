#!/usr/bin/env bash
# Exercise both entry points with a private HOME and stand-in executables.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_DATA_HOME="$tmp/data" PATH="$tmp/bin:/usr/bin"
mkdir -p "$tmp/bin" "$HOME/.local/bin" "$XDG_DATA_HOME/wispr-flow"
ln -s "$root/.local/bin/caelestia-shell-update" "$HOME/.local/bin/"
touch "$XDG_DATA_HOME/wispr-flow/Wispr-Flow-Edge-Glow.AppImage"
cat > "$tmp/bin/caelestia" <<'MOCK'
#!/bin/bash
echo "$*" >> "$HOME/log"
[[ ${1:-} != update || ${2:-} == --help ]] || paru -Syu
MOCK
for name in paru python3; do
    cat > "$tmp/bin/$name" <<'MOCK'
#!/bin/bash
echo "${0##*/} $*" >> "$HOME/log"
MOCK
done
chmod +x "$tmp/bin/"*
source "$root/.local/bin/caelestia-shell-update"
run_official_update routine
run_official_update
zsh -f -c 'source "$1"; caelestia update; caelestia update --help; caelestia shell' _ "$root/.config/zsh/aliases.zsh"
sed "s|$root/.local/bin/../../setup|setup|g" "$tmp/log" > "$tmp/actual"
diff -u "$tmp/actual" - <<'EXPECTED'
update --noconfirm
paru -Syu --ignoredevel quickshell-git
python3 setup/wispr-flow.py
update --noconfirm
paru -Syu
python3 setup/wispr-flow.py
update
paru -Syu
python3 setup/wispr-flow.py
update --help
shell
EXPECTED
echo 'Update entry points passed'
