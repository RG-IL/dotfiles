#!/usr/bin/env bash
# Exercise the installed CLI against the real local migration inputs, offline.
set -euo pipefail
root=$(cd "$(dirname "$(realpath "$0")")/../.." && pwd)
state=${XDG_STATE_HOME:-$HOME/.local/state}/caelestia
config=${XDG_CONFIG_HOME:-$HOME/.config}/caelestia
if [[ ! -f $state/dots-state.json || ! -d $state/dots/.git ]]; then
    echo 'SKIP CLI migration check: no local Caelestia dots state or checkout.'
    exit 0
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp"/{state/caelestia,config/caelestia,bin,.local/bin}
cp "$state/dots-state.json" "$tmp/state/caelestia/"
for file in cli.json dots.json; do
    if [[ -f $config/$file ]]; then cp "$config/$file" "$tmp/config/caelestia/"; fi
done
git clone -q --bare --no-local "$state/dots" "$tmp/source.git"
cp -r "$tmp/config" "$tmp/original-config"
cp -r "$tmp/state" "$tmp/original-state"
cat > "$tmp/bin/paru" <<'MOCK'
#!/bin/bash
echo "$*" >> "$HOME/transactions"
MOCK
chmod +x "$tmp/bin/paru"
ln -s /repo/.local/bin/caelestia-shell-update "$tmp/.local/bin/"
bwrap --unshare-all --die-with-parent --new-session --clearenv \
    --ro-bind /usr /usr --ro-bind /etc /etc --symlink usr/bin /bin \
    --ro-bind /var/lib/pacman /var/lib/pacman \
    --symlink usr/lib /lib --symlink usr/lib /lib64 --dev /dev --proc /proc \
    --tmpfs /tmp --tmpfs /run --ro-bind "$root" /repo --bind "$tmp" /home/test \
    --ro-bind "${CAELESTIA_TEST_CLI:-/usr/bin/caelestia}" /home/test/bin/caelestia \
    --setenv HOME /home/test --setenv PATH /home/test/bin:/usr/bin \
    --setenv XDG_CONFIG_HOME /home/test/config --setenv XDG_STATE_HOME /home/test/state \
    --setenv GIT_ALLOW_PROTOCOL file --setenv LANG C.UTF-8 --chdir /home/test \
    bash -eu <<'CHECK'
# A separate copy keeps the direct CLI probe independent of the updater tests.
cp -r state probe-state
cp -r config probe-config
if XDG_STATE_HOME=$HOME/probe-state XDG_CONFIG_HOME=$HOME/probe-config \
    caelestia update --source "file://$HOME/source.git" --branch "$(git --git-dir=source.git symbolic-ref --short HEAD)" --no-upgrade --noconfirm >probe.log 2>&1; then
    echo 'Direct CLI migration completed in isolation.'
elif grep -Fq 'Group compositor: needs at least 1 pick(s), got 0' probe.log; then
    echo 'Reproduced CLI compositor rejection. Checking both Stow update paths.'
else
    tail -15 probe.log >&2
    exit 1
fi
: > transactions
source /repo/.local/bin/caelestia-shell-update
run_package_update routine
zsh -f -c 'source /repo/.config/zsh/aliases.zsh; caelestia update'
diff -qr original-config config
diff -qr original-state state
diff -u - transactions <<'EXPECTED'
-Syu --noconfirm --ignoredevel quickshell-git
-Syu --ignoredevel quickshell-git
EXPECTED
echo 'Menu and Zsh upgrades passed with the installed CLI and local dots state.'
CHECK
