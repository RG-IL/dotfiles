# Shared by the update, login, and manual restart commands.
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
shell_config="$config_home/quickshell/caelestia"
shell_deploy="${XDG_DATA_HOME:-$HOME/.local/share}/caelestia/shell"
shell_overrides="$config_home/caelestia/shell-overrides"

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
    if ! command -v bwrap >/dev/null || ! command -v labwc >/dev/null; then
        printf 'Install bubblewrap and labwc to test Caelestia startup.\n' >&2
        return 1
    fi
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

publish_shell() {
    local release=$1 mode=$2
    if [[ "$mode" == --setup && ! -e "$shell_config" && ! -L "$shell_config" ]]; then
        point_shell_link "$release" "$shell_config"
    else
        point_shell_link "$release" "$shell_deploy/prepared" || return 1
        if [[ "$mode" != --noconfirm ]]; then
            printf '\nShell build prepared. Activate and restart when ready.\n  %q\n' "$HOME/.local/bin/caelestia-shell-pr"
        fi
    fi
}

shell_matches_release() {
    local build=$1 repo=$2 tag=$3 release=$4 revision=$5 version
    if [[ -f "$build/.upstream-release" ]]; then
        [[ $(<"$build/.upstream-release") == "$tag $release" ]]
    else
        # Check the packaged version too. A legacy fork build can already
        # contain development commits that were released after it was built.
        version=$("$build/build/lib/version" --terse | sed -n '2p') || return 1
        [[ "$version" == "${tag#v}" ]] && git -C "$repo" merge-base --is-ancestor "$release" "$revision"
    fi
}

activate_shell_update() (
    exec {publish_lock}>&- {update_lock_fd}>&-
    "$script_dir/caelestia-shell-pr" --activate "$1"
    printf 'Caelestia is active at %s.\n' "$(shell_build_revision "$1")"
)

prepare_shell() (
    local repo=$1 branch=$2 release_tag=$3 release_revision=$4 mode=$5
    local prepared active previous candidate candidate_revision revision package_state
    local cached="" fallback="" upstream_release="" scratch base="" release="" new_base="" new_overlay="" daily_revision=""
    local -a candidates
    local -a overrides=() version_option=()
    mkdir -p -- "$shell_deploy/releases"
    exec {publish_lock}>"$shell_deploy/activation.lock"
    flock "$publish_lock"
    prepared=$(readlink -e -- "$shell_deploy/prepared" || true)
    active=$(readlink -e -- "$shell_config" || true)
    previous=$(readlink -e -- "$shell_deploy/previous" || true)
    candidates=("$prepared" "$active" "$previous")
    if [[ "$mode" == --noconfirm ]]; then
        candidates=("$active" "$prepared" "$previous")
    fi
    for candidate in "${candidates[@]}"; do
        shell_ready "$candidate" || continue
        candidate_revision=$(shell_build_revision "$candidate") || continue
        fallback=${fallback:-$candidate}
        if [[ "$mode" == --apply-overrides ]] ||
            shell_matches_release "$candidate" "$repo" "$release_tag" "$release_revision" "$candidate_revision"; then
            cached=$candidate
            break
        fi
    done

    if [[ "$mode" == --apply-overrides ]]; then
        if [[ -z "$cached" ]]; then
            printf 'Install Caelestia before applying shell overrides.\n' >&2
            exit 1
        fi
        base=$cached
        if [[ -f "$cached/.base-build" ]]; then
            base="$shell_deploy/releases/$(<"$cached/.base-build")"
        fi
        if ! shell_ready "$base"; then
            printf 'The original build for these overrides is unavailable.\n' >&2
            exit 1
        fi
    elif [[ -n "$cached" ]]; then
        upstream_release="$release_tag $release_revision"
        if [[ "$mode" == --noconfirm ]]; then
            if [[ ! -f "$cached/.upstream-release" ]]; then
                printf '%s\n' "$upstream_release" > "$cached/.upstream-release"
            fi
            flock -u "$publish_lock"
            run_official_update
            if [[ "$cached" == "$active" || "$cached" == "$previous" ]]; then
                printf 'Release %s has already been installed.\n' "$release_tag"
                return
            fi
            flock "$publish_lock"
        fi
    elif [[ "$mode" == --rebuild && -n "$fallback" ]]; then
        cached=$fallback
    elif [[ -z "$mode" ]]; then
        printf 'Use Update → Caelestia to synchronize and install %s.\n' "$release_tag"
        return
    else
        flock -u "$publish_lock"
        git -C "$repo" fetch --no-tags origin "refs/heads/$branch"
        revision=$(git -C "$repo" rev-parse --verify 'FETCH_HEAD^{commit}')
        flock "$publish_lock"
        if [[ "$mode" == --noconfirm ]]; then
            daily_revision=$revision
            upstream_release="$release_tag $release_revision"
        elif git -C "$repo" merge-base --is-ancestor "$release_revision" "$revision"; then
            upstream_release="$release_tag $release_revision"
            printf 'Preparing origin/%s at %s for %s.\n' "$branch" "$revision" "$release_tag"
        elif [[ "$mode" == --setup && -z "$fallback" ]]; then
            if ! upstream_release=$(previous_daily_release "$repo" "$revision" "$release_tag"); then
                printf 'Could not identify a stable release in origin/%s.\n' "$branch" >&2
                exit 1
            fi
            printf 'Preparing origin/%s at %s for %s while %s is pending.\n' \
                "$branch" "$revision" "${upstream_release%% *}" "$release_tag"
        else
            printf 'Waiting for %s to reach origin/%s.\n' "$release_tag" "$branch"
            cached=$fallback
            if [[ -z "$cached" ]]; then
                if [[ "$mode" == --setup || "$mode" == --rebuild ]]; then
                    exit 1
                fi
                return
            fi
        fi
    fi
    if [[ -n "$cached" && "$mode" != --apply-overrides && "$mode" != --rebuild ]]; then
        package_state=$(shell_package_state) || exit 1
        if ! validate_prepared_shell "$cached" "$package_state" &&
            ! recheck_shell_startup "$cached" "$package_state"; then
            printf 'Could not validate the existing build. Run caelestia-shell-update --rebuild to rebuild it.\n' >&2
            exit 1
        fi
        if [[ -n "$upstream_release" ]]; then
            if [[ ! -f "$cached/.upstream-release" ]]; then
                printf '%s\n' "$upstream_release" > "$cached/.upstream-release"
            fi
            printf 'A shell build already exists for %s.\n' "$release_tag"
            if [[ "$cached" != "$active" ]]; then
                publish_shell "$cached" "$mode"
                if [[ "$mode" == --noconfirm ]]; then
                    flock -u "$publish_lock"
                    activate_shell_update "$cached"
                fi
            fi
        fi
        return
    fi
    if [[ -n "$cached" ]]; then
        revision=$(shell_build_revision "$cached")
        if [[ -z "$upstream_release" && -f "$cached/.upstream-release" ]]; then
            upstream_release=$(<"$cached/.upstream-release")
        fi
    fi
    flock -u "$publish_lock"

    scratch=$(mktemp -d)
    cleanup() {
        if [[ -f "$scratch/source/.git" ]]; then
            git -C "$repo" worktree remove --force "$scratch/source" || true
        fi
        rm -rf -- "$scratch"
        [[ -z "$new_base" ]] || rm -rf -- "$new_base"
        [[ -z "$new_overlay" ]] || rm -rf -- "$new_overlay"
    }
    trap cleanup EXIT

    if [[ -n "$daily_revision" ]]; then
        git -C "$repo" worktree add --detach "$scratch/source" "$daily_revision"
        merge_official_main "$scratch/source" "$release_revision" "$release_tag"
        revision=$(git -C "$scratch/source" rev-parse --verify HEAD)
        run_official_update
    fi
    package_state=$(shell_package_state) || exit 1

    if [[ -n "$daily_revision" && "$revision" == "$(shell_build_revision "$active" || true)" ]]; then
        flock "$publish_lock"
        if [[ $(readlink -e -- "$shell_config") == "$active" ]] &&
            { validate_prepared_shell "$active" "$package_state" || recheck_shell_startup "$active" "$package_state"; }; then
            publish_daily "$daily_revision" "$revision"
            printf '%s\n' "$upstream_release" > "$active/.upstream-release"
            printf 'The active shell already uses %s.\n' "$revision"
            return
        fi
        flock -u "$publish_lock"
    fi

    if [[ -z "$base" ]]; then
        if [[ -n "$upstream_release" ]]; then
            version_option=(-DVERSION="${upstream_release%% *}")
        fi
        new_base=$(mktemp -d "$shell_deploy/releases/${revision:0:12}.XXXXXXXX")
        base=$new_base
        if [[ ! -f "$scratch/source/.git" ]]; then
            git -C "$repo" worktree add --detach "$scratch/source" "$revision"
        fi
        cmake -S "$scratch/source" -B "$scratch/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_INSTALL_PREFIX="$base" -DINSTALL_QSCONFDIR=. \
            -DINSTALL_QMLDIR=build/qml -DINSTALL_LIBDIR=build/lib "${version_option[@]}"
        cmake --build "$scratch/build" --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-4}"
        cmake --install "$scratch/build"
        printf '%s\n' "$revision" > "$base/.revision"
    fi
    if ! shell_ready "$base"; then
        printf 'The prepared shell is missing its native modules.\n' >&2
        exit 1
    fi

    release=$base
    if [[ -d "$shell_overrides" ]]; then
        (
            cd -- "$shell_overrides"
            find -L . -type f \( -path './shell.qml' -o \( \
                \( -path './components/*' -o -path './modules/*' -o -path './services/*' -o -path './daemons/*' -o -path './utils/*' \) \
                \( -name '*.qml' -o -name '*.js' -o -name '*.mjs' \) \) \) -print0
        ) > "$scratch/overrides"
        mapfile -d '' -t overrides < "$scratch/overrides"
    fi
    if (( ${#overrides[@]} )); then
        new_overlay=$(mktemp -d "$shell_deploy/releases/${revision:0:12}.overrides.XXXXXXXX")
        release=$new_overlay
        cp -a --reflink=auto -- "$base/." "$release"
        (cd -- "$shell_overrides" && cp -L --parents -- "${overrides[@]}" "$release")
        printf '%s\n' "${base##*/}" > "$release/.base-build"
    elif [[ "$mode" == --apply-overrides && "$base" == "$cached" ]]; then
        printf 'No override files in %s.\n' "$shell_overrides"
        return
    fi

    flock "$publish_lock"
    recheck_shell_startup "$release" "$package_state" || exit 1
    if [[ -n "$upstream_release" && ! -f "$release/.upstream-release" ]]; then
        printf '%s\n' "$upstream_release" > "$release/.upstream-release"
    fi
    if [[ -n "$daily_revision" ]]; then
        publish_daily "$daily_revision" "$revision"
    fi
    publish_shell "$release" "$mode" || exit 1
    new_base=""
    new_overlay=""
    if [[ "$mode" == --noconfirm ]]; then
        flock -u "$publish_lock"
        activate_shell_update "$release"
    fi
)

start_shell() (
    local target=$1
    export QML_IMPORT_PATH="$target/build/qml"
    export QML2_IMPORT_PATH="$target/build/qml"
    export CAELESTIA_LIB_DIR="$target/build/lib"
    qs -c caelestia -n -d || exit $?
    timeout 3 qs -c caelestia ipc show >/dev/null
)
