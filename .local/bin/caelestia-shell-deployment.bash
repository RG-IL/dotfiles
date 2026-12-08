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

prepare_shell() (
    local repo=$1 revision=$2 package_state prepared active scratch release installed=false
    mkdir -p -- "$shell_deploy/releases"
    package_state=$(LC_ALL=C pacman -Q | sha256sum)
    prepared=$(readlink -e -- "$shell_deploy/prepared" || true)
    if shell_ready "$prepared" &&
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

    # Load the installed QML plugins in isolation before offering this build.
    mkdir -m 700 -- "$scratch/runtime"
    cat > "$scratch/probe.qml" <<'EOF'
import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.State

ShellRoot {
    Timer {
        interval: 10
        running: true
        onTriggered: Qt.exit(GlobalConfig.launcher && PersistentState ? 0 : 1)
    }
}
EOF
    env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DBUS_SESSION_BUS_ADDRESS \
        QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR="$scratch/runtime" \
        XDG_CONFIG_HOME="$scratch/config" XDG_STATE_HOME="$scratch/state" \
        XDG_CACHE_HOME="$scratch/cache" XDG_DATA_HOME="$scratch/data" \
        QML_IMPORT_PATH="$release/build/qml" QML2_IMPORT_PATH="$release/build/qml" \
        CAELESTIA_LIB_DIR="$release/build/lib" timeout 10 qs -p "$scratch/probe.qml"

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
