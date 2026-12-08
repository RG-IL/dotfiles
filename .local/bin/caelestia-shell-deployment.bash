# Shared by the update, login, and manual restart commands.
shell_config="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/caelestia"
shell_deploy="${XDG_DATA_HOME:-$HOME/.local/share}/caelestia/shell"

point_shell_link() (
    local target=$1 link=$2 staging
    if [[ -e "$link" && ! -L "$link" ]]; then
        printf 'Cannot replace %s because it is a directory or file.\n' "$link" >&2
        exit 1
    fi
    mkdir -p -- "$(dirname -- "$link")"
    staging=$(mktemp -d "$(dirname -- "$link")/.caelestia-link.XXXXXXXX")
    trap 'rm -rf -- "$staging"' EXIT
    ln -s -- "$target" "$staging/link"
    mv -Tf -- "$staging/link" "$link"
)

shell_ready() {
    [[ -n "$1" && -f "$1/shell.qml" &&
        -f "$1/build/qml/Caelestia/Config/qmldir" &&
        -f "$1/build/qml/Caelestia/State/qmldir" &&
        -x "$1/build/lib/version" ]]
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

prepare_shell() (
    local repo=$1 revision=$2 package_state prepared active scratch release installed=false
    mkdir -p -- "$shell_deploy/releases"
    package_state=$(LC_ALL=C pacman -Q | sha256sum)
    prepared=$(readlink -e -- "$shell_deploy/prepared" || true)
    if shell_ready "$prepared" && [[ -f "$prepared/.startup-checked" ]] &&
        [[ $(cat -- "$prepared/.revision") == "$revision" &&
            $(cat -- "$prepared/.packages") == "$package_state" ]]; then
        printf 'The prepared shell is current.\n'
        return
    fi
    active=$(readlink -e -- "$shell_config" || true)
    if shell_ready "$active" && [[ -f "$active/.revision" && -f "$active/.packages" &&
        $(cat -- "$active/.revision") == "$revision" &&
        $(cat -- "$active/.packages") == "$package_state" ]]; then
        printf 'The active shell is current.\n'
        return
    fi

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
    exec {publish_lock}>"$shell_deploy/activation.lock"
    flock "$publish_lock"
    point_shell_link "$release" "$shell_deploy/prepared"
    installed=true
)

start_shell() (
    local target=$1
    export QML_IMPORT_PATH="$target/build/qml"
    export QML2_IMPORT_PATH="$target/build/qml"
    export CAELESTIA_LIB_DIR="$target/build/lib"
    qs -c caelestia -n -d || exit $?
    timeout 3 qs -c caelestia ipc show >/dev/null
)
