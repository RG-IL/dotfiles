#!/usr/bin/env bash
# Exercise the real updater against local Git repos, fake packages and a fake build.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_ALLOW_PROTOCOL=file
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.org GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.org
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE DBUS_SESSION_BUS_ADDRESS WAYLAND_DISPLAY
notify-send() { :; }
source "$root/.local/bin/caelestia-shell-update"
repo="$tmp/fork"
upstream="$tmp/main"
git init -q -b main "$upstream"
git -C "$upstream" commit -qm base --allow-empty
stable=$(git -C "$upstream" rev-parse HEAD)
git clone -q "$upstream" "$repo"
git -C "$repo" switch -qc daily
git init --bare -q "$tmp/remote"
git -C "$repo" remote set-url origin "$tmp/remote"
git -C "$repo" push -q origin daily
mkdir -p "$shell_deploy/releases" "$XDG_CONFIG_HOME/quickshell"
exec {update_lock_fd}>"$shell_deploy/update.lock"
pacman() { cat "$HOME/packages"; }
printf '%s\n' 'openai-codex 1' 'qt6-base 1' 'quickshell-git 1' 'libqalculate 1' 'caelestia-lib 1' > "$HOME/packages"
check_shell_startup() { echo check >> "$tmp/log"; [[ ! -f "$tmp/broken" ]]; }
run_package_update() { echo upgrade >> "$tmp/log"; }
activate_shell_update() { echo activate >> "$tmp/log"; }
cmake() {
    echo compile >> "$tmp/log"
    [[ ! -f "$tmp/fail-build" ]] || return 1
    for arg; do
        if [[ $arg == -DCMAKE_INSTALL_PREFIX=* ]]; then
            fixture "${arg#*=}"
        fi
    done
}
fixture() {
    mkdir -p "$1/build/qml/Caelestia/"{Config,Services} "$1/build/lib"
    touch "$1/shell.qml" "$1/build/qml/Caelestia/"{Config,Services}/qmldir
    ln -s /usr/bin/true "$1/build/lib/version"
}
# v2.7 ships a component manifest instead of the version executable.
modern="$tmp/modern"
fixture "$modern"
rm "$modern/build/lib/version"
mkdir -p "$modern/share/caelestia/components"
printf '[Component]\nVersion=1\n' > "$modern/share/caelestia/components/caelestia-shell.ini"
shell_ready "$modern"
manifest="$XDG_DATA_HOME/caelestia/components/caelestia-shell.ini"
publish_shell "$modern" --setup
link_shell_manifest
[[ $manifest -ef $modern/share/caelestia/components/caelestia-shell.ini ]]
rm "$manifest"
echo other > "$manifest"
link_shell_manifest
[[ $(<"$manifest") == other ]]
rm "$shell_config"
shell_matches_release "$modern" "$repo" v1 "$stable" "$stable"
if shell_matches_release "$modern" "$repo" v2 "$stable" "$stable"; then exit 1; fi

first=$shell_deploy/releases/initial
fixture "$first"
echo "$stable" > "$first/.revision"
echo "v1 $stable" > "$first/.upstream-release"
ln -s "$first" "$shell_config"
update() {
    : > "$tmp/log"
    prepare_shell "$repo" daily "$1" "$2" --noconfirm
}
expect_failure() {
    set +e
    (set -e; update "$@") > "$tmp/err" 2>&1
    status=$?
    set -e
    [[ $status != 0 && $(readlink "$shell_config") == "$first" ]]
    ! grep -q activate "$tmp/log" || exit 1
}
update v1 "$stable"
[[ $(cat "$tmp/log") == upgrade ]]
cp -a "$first" "$tmp/manual"
echo stale > "$tmp/manual/.packages"
touch "$tmp/manual/.startup-checked"
ln -s "$tmp/manual" "$shell_deploy/prepared"
update v1 "$stable"
validate_prepared_shell "$tmp/manual"
[[ $(cat "$tmp/log") == $'upgrade\ncheck' ]]
# An application upgrade must leave a validated candidate alone, silently.
sed -i 's/openai-codex 1/openai-codex 2/' "$HOME/packages"
update v1 "$stable" > "$tmp/output" 2>&1
[[ ! -s "$tmp/output" && $(cat "$tmp/log") == upgrade ]]
for package in qt6-base quickshell-git libqalculate caelestia-lib; do
    sed -i "s/^$package 1$/$package 2/" "$HOME/packages"
    update v1 "$stable"
    [[ $(cat "$tmp/log") == $'upgrade\ncheck' ]]
    update v1 "$stable"
    [[ $(cat "$tmp/log") == upgrade ]]
done
rm "$tmp/manual/.startup-checked"
update v1 "$stable"
[[ $(cat "$tmp/log") == $'upgrade\ncheck' ]]
touch "$tmp/broken"; echo old > "$tmp/manual/.packages"
expect_failure v1 "$stable"
[[ $(cat "$tmp/manual/.packages") == old ]]
rm "$tmp/broken" "$shell_deploy/prepared"
# Check that an override layers onto the selected base and removal restores it.
mkdir -p "$shell_overrides/modules"
echo original > "$first/shell.qml"
echo changed > "$shell_overrides/shell.qml"
prepare_shell "$repo" daily '' '' --apply-overrides
overlay=$(readlink -e "$shell_deploy/prepared")
[[ $(<"$overlay/shell.qml") == changed && $(<"$first/shell.qml") == original ]]
[[ $(<"$overlay/.base-build") == initial ]]
rm "$shell_overrides/shell.qml"
prepare_shell "$repo" daily '' '' --apply-overrides
[[ $(readlink -e "$shell_deploy/prepared") == "$first" ]]
rm "$shell_deploy/prepared"
# A rejected release stays rejected on routine updates.
echo "$stable" > "$shell_deploy/rollback"
update v1 "$stable"
[[ $(cat "$tmp/log") == upgrade ]]
rm "$shell_deploy/rollback"
echo local > "$repo/file"; git -C "$repo" add file; git -C "$repo" commit -qm local
git -C "$repo" push -q origin daily
local_rev=$(git -C "$repo" rev-parse HEAD)
echo "$local_rev" > "$first/.revision"
echo conflict > "$upstream/file";git -C "$upstream" add file;git -C "$upstream" commit -qm conflict
expect_failure v2 "$(git -C "$upstream" rev-parse HEAD)"
grep -q 'merge conflicts' "$tmp/err"
[[ ! -s "$tmp/log" ]]
git -C "$upstream" rm -q file; git -C "$upstream" commit -qm resolved
new=$(git -C "$upstream" rev-parse HEAD)
for failure in fail-build broken; do
    touch "$tmp/$failure"
    expect_failure v2 "$new"
    [[ $(git -C "$tmp/remote" rev-parse daily) == "$local_rev" ]]
    rm "$tmp/$failure"
done
update v2 "$new"
git -C "$tmp/remote" merge-base --is-ancestor "$new" daily
git -C "$tmp/remote" merge-base --is-ancestor "$local_rev" daily
grep -qx activate "$tmp/log"
# A broken activation must restore the previous link without a real kill.
mkdir "$tmp/bin"
cp "$root/.local/bin/caelestia-shell-deployment.bash" "$tmp/bin/"
cp "$root/.local/bin/caelestia-shell-pr" "$tmp/bin/activate"
cat >> "$tmp/bin/caelestia-shell-deployment.bash" <<'FAKE'
stop_shell() { :; }
pacman() { cat "$HOME/packages"; }
start_shell() { [[ "$1" == "$HOME/data/caelestia/shell/releases/initial" ]]; }
FAKE
if bash "$tmp/bin/activate"; then exit 1; fi
[[ $(readlink "$shell_config") == "$first" && ! -L $shell_deploy/prepared ]]
# Documentation, tests and CI should neither force a build nor enter the installation.
mkdir -p "$repo"/{modules,docs,tests,.github/workflows} "$first/modules"
echo original > "$repo/modules/Menu.qml"
cp "$repo/modules/Menu.qml" "$first/modules/"
git -C "$repo" add modules
git -C "$repo" commit -qm interface
git -C "$repo" rev-parse HEAD > "$first/.revision"
touch "$repo"/{README.md,docs/guide.txt,tests/launcher.cjs,.github/workflows/lint.yml}
git -C "$repo" add README.md docs tests .github
git -C "$repo" commit -qm documentation
reuse_shell_native "$repo" "$first" HEAD "$tmp/docs-only"
[[ ! -e $tmp/docs-only/README.md && ! -e $tmp/docs-only/docs && ! -e $tmp/docs-only/tests && ! -e $tmp/docs-only/.github ]]
echo changed > "$repo/modules/Menu.qml"
git -C "$repo" commit -qam launcher
ini=share/caelestia/components/caelestia-shell.ini
mkdir -p "$first/${ini%/*}"
echo GitRevision=original > "$first/$ini"
reuse_shell_native "$repo" "$first" HEAD "$tmp/mixed"
[[ $(<"$tmp/mixed/$ini") == "GitRevision=$(git -C "$repo" rev-parse HEAD)" ]]
[[ $(<"$first/$ini") == GitRevision=original ]]
[[ $(<"$tmp/mixed/modules/Menu.qml") == changed && $(<"$first/modules/Menu.qml") == original ]]
touch "$repo/CMakeLists.txt"
git -C "$repo" add CMakeLists.txt
git -C "$repo" commit -qm native
if reuse_shell_native "$repo" "$first" HEAD "$tmp/native"; then exit 1; fi
echo 'Deployment scenarios passed'
