# Shared by the update, login, and manual restart commands.
shell_config="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/caelestia"
shell_deploy="${XDG_DATA_HOME:-$HOME/.local/share}/caelestia/shell"

point_shell_link() (
    local target=$1 link=$2 staging
    if [[ -e "$link" && ! -L "$link" ]]; then
        printf 'Cannot replace %s because it is a directory or file.\n' "$link" >&2
        exit 1
    fi
    mkdir -p -- "$(dirname -- "$link")" || exit 1
    staging=$(mktemp -d "$(dirname -- "$link")/.caelestia-link.XXXXXXXX") || exit 1
    trap 'rm -rf -- "$staging"' EXIT
    ln -s -- "$target" "$staging/link" || exit 1
    mv -Tf -- "$staging/link" "$link"
)

shell_ready() {
    [[ -n "$1" && -f "$1/shell.qml" &&
        -f "$1/build/qml/Caelestia/Config/qmldir" &&
        -f "$1/build/qml/Caelestia/Services/qmldir" &&
        -x "$1/build/lib/version" ]]
}

shell_package_state() (
    set -o pipefail
    LC_ALL=C pacman -Q | sha256sum
)

shell_build_revision() {
    local release=$1 revision
    [[ -n "$release" && -f "$release/.revision" ]] || return 1
    revision=$(cat -- "$release/.revision") || return 1
    [[ "$revision" =~ ^[0-9a-f]{40}$ ]] || return 1
    printf '%s\n' "$revision"
}

validate_prepared_shell() {
    local release=$1 package_state=${2:-}
    if ! shell_ready "$release" || [[ ! -s "$release/.revision" || ! -f "$release/.startup-checked" ]]; then
        printf 'The shell build is missing files or a successful startup check.\n' >&2
        return 1
    fi
    if [[ -z "$package_state" ]]; then
        package_state=$(shell_package_state) || return 1
    fi
    if [[ ! -f "$release/.packages" || $(cat -- "$release/.packages") != "$package_state" ]]; then
        printf 'The installed packages changed after this build was prepared.\n' >&2
        return 1
    fi
}

check_shell_startup() {
    local release=$1 log=$2
    printf 'Testing full Caelestia startup in an isolated Wayland session.\n'

    # Give the test its own display, home directory, and runtime services.
    if ! timeout -k 2 20 bwrap --unshare-all --die-with-parent --new-session --clearenv \
        --ro-bind / / --tmpfs "$HOME" --tmpfs /run --tmpfs /tmp --dev /dev --proc /proc \
        --ro-bind "$release" /run/caelestia-test/shell --chdir /tmp \
        --setenv HOME "$HOME" --setenv PATH /usr/bin \
        --setenv XDG_RUNTIME_DIR /run/caelestia-test/runtime \
        --setenv XDG_CONFIG_HOME /tmp/config --setenv XDG_CONFIG_DIRS /tmp/config \
        --setenv XDG_DATA_HOME /tmp/data \
        --setenv XDG_STATE_HOME /tmp/state --setenv XDG_CACHE_HOME /tmp/cache \
        --setenv DBUS_SESSION_BUS_ADDRESS unix:path=/run/no-session-bus \
        --setenv DBUS_SYSTEM_BUS_ADDRESS unix:path=/run/no-system-bus \
        --setenv WLR_BACKENDS headless --setenv WLR_RENDERER pixman --setenv WLR_HEADLESS_OUTPUTS 1 \
        --setenv QT_QPA_PLATFORM wayland --setenv QT_QUICK_BACKEND software \
        --setenv QML_IMPORT_PATH /run/caelestia-test/shell/build/qml \
        --setenv QML2_IMPORT_PATH /run/caelestia-test/shell/build/qml \
        --setenv CAELESTIA_LIB_DIR /run/caelestia-test/shell/build/lib \
        bash -eu -s > "$log" 2>&1 <<'EOF'
mkdir -m 700 -- "$XDG_RUNTIME_DIR"
mkdir /tmp/labwc
printf '<labwc_config><core><xwayland>no</xwayland></core></labwc_config>\n' > /tmp/labwc/rc.xml
labwc -C /tmp/labwc &
compositor=$!
until [[ -n "${WAYLAND_DISPLAY:-}" ]]; do
    kill -0 "$compositor"
    for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
        if [[ -S "$socket" ]]; then
            export WAYLAND_DISPLAY="${socket##*/}"
            break
        fi
    done
    sleep 0.1
done

config=/run/caelestia-test/shell/shell.qml
qs -p "$config" &
shell_pid=$!
while kill -0 "$compositor" && kill -0 "$shell_pid"; do
    if timeout -k 1 1 qs -p "$config" ipc show > /tmp/ipc 2>/dev/null &&
        grep -qx 'target drawers' /tmp/ipc; then
        exit 0
    fi
    sleep 0.1
done
exit 1
EOF
    then
        printf 'The candidate shell failed its isolated startup check.\n' >&2
        cat -- "$log" >&2
        return 1
    fi
    printf 'Full shell startup check passed.\n'
}

recheck_shell_startup() (
    local release=$1 package_state=$2 scratch current_state
    shell_ready "$release" || exit 1
    scratch=$(mktemp -d "$release/.startup-check.XXXXXXXX") || exit 1
    trap 'rm -rf -- "$scratch"' EXIT
    check_shell_startup "$release" "$scratch/startup.log" || exit 1
    current_state=$(shell_package_state) || exit 1
    if [[ "$current_state" != "$package_state" ]]; then
        printf 'Installed packages changed during the startup check. Run the updater again.\n' >&2
        exit 1
    fi
    printf '%s\n' "$package_state" > "$scratch/packages" &&
        mv -Tf -- "$scratch/packages" "$release/.packages" &&
        touch -- "$release/.startup-checked"
)

show_prepared_shell() {
    local release=$1 mode=$2
    if [[ "$mode" == --setup && ! -e "$shell_config" && ! -L "$shell_config" ]]; then
        point_shell_link "$release" "$shell_config"
    else
        printf '\nShell build prepared. Activate and restart when ready.\n  %q\n' "$HOME/.local/bin/caelestia-shell-pr"
    fi
}

prepare_shell() (
    local repo=$1 source_revision=$2 release_revision=$3 release_tag=$4 mode=$5 source_name=$6
    local local_ref=${7:-} previous_local_revision=${8:-}
    local revision package_state prepared active prepared_revision active_revision required_revision
    local cached="" variant scratch release installed=false
    mkdir -p -- "$shell_deploy/releases"
    exec {publish_lock}>"$shell_deploy/activation.lock"
    flock "$publish_lock"
    package_state=$(shell_package_state) || exit 1
    prepared=$(readlink -e -- "$shell_deploy/prepared" || true)
    active=$(readlink -e -- "$shell_config" || true)
    prepared_revision=$(shell_build_revision "$prepared" || true)
    active_revision=$(shell_build_revision "$active" || true)
    required_revision=$release_revision
    revision=$source_revision

    if ! git -C "$repo" merge-base --is-ancestor "$release_revision" "$source_revision"; then
        printf 'Waiting for %s to reach %s.\n' "$release_tag" "$source_name"
        revision=""
        required_revision=""
    fi
    if [[ -n "$prepared_revision" ]] &&
        git -C "$repo" merge-base --is-ancestor "$prepared_revision" "$source_revision" &&
        git -C "$repo" merge-base --is-ancestor "${required_revision:-$prepared_revision}" "$prepared_revision"; then
        cached=$prepared
        variant=prepared
        revision=$prepared_revision
    elif [[ -n "$active_revision" ]] &&
        git -C "$repo" merge-base --is-ancestor "$active_revision" "$source_revision" &&
        git -C "$repo" merge-base --is-ancestor "${required_revision:-$active_revision}" "$active_revision"; then
        cached=$active
        variant=active
        revision=$active_revision
    fi
    if [[ -n "$cached" && "$mode" != --rebuild ]]; then
        if ! validate_prepared_shell "$cached" "$package_state" &&
            ! recheck_shell_startup "$cached" "$package_state"; then
            printf 'Could not validate the existing build. Run caelestia-shell-update --rebuild to rebuild it.\n' >&2
            exit 1
        fi
        if [[ -n "$required_revision" ]]; then
            printf 'The %s shell already includes %s.\n' "$variant" "$release_tag"
        fi
        if [[ "$variant" == prepared ]]; then
            show_prepared_shell "$cached" "$mode"
        fi
        return
    fi
    if [[ -z "$revision" ]]; then
        if [[ "$mode" == --setup || "$mode" == --rebuild ]]; then
            printf 'No fork build is available for this operation yet.\n' >&2
            exit 1
        fi
        return
    fi
    flock -u "$publish_lock"

    scratch=$(mktemp -d)
    release=$(mktemp -d "$shell_deploy/releases/${revision:0:12}.XXXXXXXX")
    cleanup() {
        if [[ -f "$scratch/source/.git" ]]; then
            git -C "$repo" worktree remove --force "$scratch/source"
        fi
        rm -rf -- "$scratch"
        if [[ "$installed" == false ]]; then
            rm -rf -- "$release"
        fi
    }
    trap cleanup EXIT

    git -C "$repo" worktree add --detach "$scratch/source" "$revision"
    cmake -S "$scratch/source" -B "$scratch/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$release" -DINSTALL_QSCONFDIR=. \
        -DINSTALL_QMLDIR=build/qml -DINSTALL_LIBDIR=build/lib
    cmake --build "$scratch/build" --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-4}"
    cmake --install "$scratch/build"
    if ! shell_ready "$release"; then
        printf 'The prepared shell is missing its native modules.\n' >&2
        exit 1
    fi

    check_shell_startup "$release" "$scratch/startup.log" || exit 1

    touch -- "$release/.startup-checked"
    printf '%s\n' "$revision" > "$release/.revision"
    printf '%s\n' "$package_state" > "$release/.packages"
    flock "$publish_lock"
    validate_prepared_shell "$release" || exit 1
    if [[ -n "$previous_local_revision" ]]; then
        if git -C "$repo" worktree list --porcelain | grep -Fx "branch $local_ref" >/dev/null; then
            printf 'Close the local launcher checkout before preparing the update.\n' >&2
            exit 1
        fi
        git -C "$repo" update-ref -m "prepare Caelestia $release_tag" "$local_ref" "$revision" "$previous_local_revision"
    fi
    if ! point_shell_link "$release" "$shell_deploy/prepared"; then
        if [[ -n "$previous_local_revision" ]]; then
            git -C "$repo" update-ref -m "restore local launcher after staging failure" "$local_ref" "$previous_local_revision" "$revision"
        fi
        exit 1
    fi
    installed=true
    show_prepared_shell "$release" "$mode"
)

start_shell() (
    local target=$1
    export QML_IMPORT_PATH="$target/build/qml"
    export QML2_IMPORT_PATH="$target/build/qml"
    export CAELESTIA_LIB_DIR="$target/build/lib"
    qs -c caelestia -n -d || exit $?
    timeout 3 qs -c caelestia ipc show >/dev/null
)
