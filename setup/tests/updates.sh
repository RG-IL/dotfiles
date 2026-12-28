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
[[ ${1:-} != update || ${2:-} == --help ]] || paru -Syu "${@:2}"
MOCK
for name in paru python3; do
    cat > "$tmp/bin/$name" <<'MOCK'
#!/bin/bash
echo "${0##*/} $*" >> "$HOME/log"
MOCK
done
cat > "$tmp/bin/quickshell" <<'MOCK'
#!/bin/bash
echo "qs $*" >> "$HOME/log"
[[ ! -f "$HOME/broken" ]]
MOCK
cat > "$tmp/bin/pacman" <<'MOCK'
#!/bin/bash
if [[ "$*" == "-Qq caelestia-shell-daily" ]]; then
    [[ -e $HOME/provider ]] || exit 1
    echo caelestia-shell-daily
    exit 0
fi
[[ "$*" == "-Qq quickshell-git" ]]
MOCK
cat >> "$tmp/bin/paru" <<'MOCK'
if [[ -f $HOME/warnings ]]; then
    echo 'warning: quickshell-git: skipping devel update check (ignored)' >&2
    echo 'warning: quickshell-git: another warning' >&2
fi
if [[ $1 == -Syu && -f $HOME/upgrade-failed ]]; then exit 1; fi
if [[ $1 == -S ]]; then
    [[ ! -f $HOME/fail ]] || exit 1
    if [[ ! -f $HOME/still-broken ]]; then rm -f "$HOME/broken"; fi
fi
MOCK
chmod +x "$tmp/bin/"*
source "$root/.local/bin/caelestia-shell-update"
run_package_update routine
run_package_update
zsh -f -c 'source "$1"; caelestia update; caelestia update --noconfirm; caelestia update --help; caelestia shell' _ "$root/.config/zsh/aliases.zsh"
sed "s|$root/.local/bin/../../setup|setup|g" "$tmp/log" > "$tmp/actual"
diff -u "$tmp/actual" - <<'EXPECTED'
paru -Syu --noconfirm --ignoredevel quickshell-git
qs --private-check-compat
python3 setup/wispr-flow.py
paru -Syu --noconfirm
qs --private-check-compat
python3 setup/wispr-flow.py
paru -Syu --ignoredevel quickshell-git
qs --private-check-compat
python3 setup/wispr-flow.py
paru -Syu --noconfirm --ignoredevel quickshell-git
qs --private-check-compat
python3 setup/wispr-flow.py
update --help
shell
EXPECTED
touch "$tmp/warnings"
run_package_update routine 2>"$tmp/stderr"
[[ $(cat "$tmp/stderr") == 'warning: quickshell-git: another warning' ]]
rm "$tmp/warnings"
touch "$tmp/upgrade-failed"
: > "$tmp/log"
if run_package_update routine; then exit 1; fi
if grep -Eq '^(qs |python3 |paru -S )' "$tmp/log"; then exit 1; fi
rm "$tmp/upgrade-failed"
for scenario in repaired fail still-broken; do
    : > "$tmp/log"
    touch "$tmp/broken" "$tmp/$scenario"
    if run_package_update routine 2>"$tmp/errors"; then
        [[ $scenario == repaired && ! -e $tmp/broken ]]
    else
        [[ $scenario != repaired ]]
        grep -q 'repair failed' "$tmp/errors"
        if grep -q python3 "$tmp/log"; then exit 1; fi
    fi
    [[ $(grep -cx 'paru -S --rebuild --noconfirm quickshell-git' "$tmp/log") == 1 ]]
    rm -f "$tmp/$scenario"
done
: > "$tmp/log"
touch "$tmp/broken"
zsh -f -c 'source "$1"; caelestia update' _ "$root/.config/zsh/aliases.zsh"
grep -qx 'paru -S --rebuild quickshell-git' "$tmp/log"
# Simulate the official install and package-sync requests without a real AUR.
: > "$tmp/log"
export CAELESTIA_PARU="$tmp/bin/paru"
wrapper="$root/setup/caelestia-update/paru"
if "$wrapper" -S --needed caelestia-shell 2>/dev/null; then exit 1; fi
touch "$tmp/provider"
"$wrapper" -S --needed caelestia-shell caelestia-cli git
"$wrapper" -D --asexplicit caelestia-shell-daily caelestia-cli git
"$wrapper" -S --needed --noconfirm caelestia-shell
diff -u "$tmp/log" - <<'EXPECTED'
paru -S --needed caelestia-cli git
paru -D --asexplicit caelestia-shell-daily caelestia-cli git
EXPECTED
echo 'Update entry points, shell provider and Qt repair passed'
