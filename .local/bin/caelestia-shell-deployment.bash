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
        ( -x "$1/build/lib/version" || -s "$1/share/caelestia/components/caelestia-shell.ini" ) ]]
}

shell_package_state() (
    set -o pipefail
    # Track the shell runtime and native plugin dependencies, not desktop apps.
    LC_ALL=C pacman -Q | grep -E \
        -e '^(quickshell(-git)?|qt6-[^ ]+|caelestia-lib(-git)?|caelestia-shell(-git)?) ' \
        -e '^(aubio|libcava|cava|libpipewire|libqalculate|ddcutil|lm_sensors|networkmanager) ' \
        -e '^(glibc|libstdc[+][+]|gcc-libs|mesa|libglvnd|wayland|libdrm|libxcb|jemalloc|cpptrace) ' |
        sha256sum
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
        printf 'Shell dependencies changed after this build was prepared.\n' >&2
        return 1
    fi
}

check_shell_startup() {
    local release=$1 log=$2
    if ! command -v bwrap >/dev/null || ! command -v labwc >/dev/null; then
        printf 'Install bubblewrap and labwc to test Caelestia startup.\n' >&2
        return 1
    fi

    # Give the test its own display, home directory, and runtime services.
    if ! timeout -k 2 20 bwrap --unshare-all --die-with-parent --new-session --clearenv \
        --ro-bind / / --tmpfs "$HOME" --tmpfs /run --tmpfs /tmp --dev /dev --proc /proc \
        --ro-bind "$release" /run/caelestia-test/shell --chdir /tmp \
        --setenv HOME "$HOME" --setenv SHELL /bin/bash --setenv PATH /usr/bin \
        --setenv XDG_RUNTIME_DIR /run/caelestia-test/runtime \
        --setenv XDG_CONFIG_HOME /tmp/config --setenv XDG_CONFIG_DIRS /tmp/config \
        --setenv XDG_DATA_HOME /tmp/data \
        --setenv XDG_DATA_DIRS /run/caelestia-test/shell/share:/usr/local/share:/usr/share \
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
}

recheck_shell_startup() (
    local release=$1 package_state=$2 scratch current_state
    shell_ready "$release" || exit 1
    scratch=$(mktemp -d "$release/.startup-check.XXXXXXXX") || exit 1
    trap 'rm -rf -- "$scratch"' EXIT
    check_shell_startup "$release" "$scratch/startup.log" || exit 1
    current_state=$(shell_package_state) || exit 1
    if [[ "$current_state" != "$package_state" ]]; then
        printf 'Shell dependencies changed during the startup check. Run the updater again.\n' >&2
        exit 1
    fi
    printf '%s\n' "$package_state" > "$scratch/packages" &&
        mv -Tf -- "$scratch/packages" "$release/.packages" &&
        touch -- "$release/.startup-checked"
)

# CLI 2 looks in XDG data locations. Follow activation and rollback via
# the stable config link, without replacing another installation's manifest.
link_shell_manifest() {
    local file=caelestia/components/caelestia-shell.ini
    local source="$shell_config/share/$file" dest="${XDG_DATA_HOME:-$HOME/.local/share}/$file"
    [[ -s $source && ! -e $dest && ! -L $dest ]] || return 0
    mkdir -p -- "${dest%/*}" && ln -sT -- "$source" "$dest"
}

publish_shell() {
    local release=$1 mode=$2
    if [[ "$mode" == --setup && ! -e "$shell_config" && ! -L "$shell_config" ]]; then
        point_shell_link "$release" "$shell_config" || return 1
        link_shell_manifest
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
        if [[ -s $build/share/caelestia/components/caelestia-shell.ini ]]; then
            version=$(sed -n 's/^Version=//p' "$build/share/caelestia/components/caelestia-shell.ini") || return 1
        else
            version=$("$build/build/lib/version" --terse | sed -n '2p') || return 1
        fi
        [[ "$version" == "${tag#v}" ]] && git -C "$repo" merge-base --is-ancestor "$release" "$revision"
    fi
}

activate_shell_update() (
    exec {publish_lock}>&- {update_lock_fd}>&-
    "$script_dir/caelestia-shell-pr" --activate "$1"
    printf 'Caelestia is active at %s.\n' "$(shell_build_revision "$1")"
)

# All pointer reads and validation happen under activation.lock. Freshness is
# measured against shell runtime packages, independent of the Git revision.
ensure_shell_valid() {
    local target=$1 state
    state=$(shell_package_state) || return 1
    if validate_prepared_shell "$target" "$state" 2>/dev/null; then
        return 0
    fi
    shell_build_revision "$target" >/dev/null || return 1
    recheck_shell_startup "$target" "$state" || {
        echo "Startup check failed for $target. Run caelestia-shell-update --rebuild to repair it." >&2
        return 1
    }
}

fetch_daily() {
    git -C "$1" fetch -q --no-tags origin "refs/heads/$2" >&2 || return 1
    git -C "$1" rev-parse --verify 'FETCH_HEAD^{commit}'
}

# Output a plan. Only an official release transition may merge upstream.
resolve_shell_target() {
    local -n plan=$1
    local repo=$2 branch=$3 tag=$4 commit=$5 mode=$6
    local active prepared previous selected active_rev
    active=$(readlink -e "$shell_config" || true)
    prepared=$(readlink -e "$shell_deploy/prepared" || true)
    previous=$(readlink -e "$shell_deploy/previous" || true)
    plan[mode]=$mode
    plan[active]=$active
    plan[prepared]=$prepared
    plan[release]="$tag $commit"
    plan[action]=stop
    case "$mode" in
        --apply-overrides|--rebuild)
            selected=${prepared:-$active}
            shell_ready "$selected" || { echo 'No installed build to customize or repair.' >&2; return 1; }
            plan[revision]=$(shell_build_revision "$selected")
            plan[release]=$(cat "$selected/.upstream-release" 2>/dev/null || true)
            plan[action]=rebuild
            if [[ $mode == --apply-overrides ]]; then
                plan[base]=$selected
                if [[ -f $selected/.base-build ]]; then
                    plan[base]="$shell_deploy/releases/$(<"$selected/.base-build")"
                fi
                plan[action]=overlay
            fi
            return ;;
        --setup)
            if shell_ready "$active"; then
                ensure_shell_valid "$active" || return 1
                link_shell_manifest
                return
            fi
            plan[action]=install
            return ;;
    esac
    if ! shell_ready "$active"; then
        echo 'No active build. Run caelestia-shell-update --setup first.' >&2
        return 1
    fi
    active_rev=$(shell_build_revision "$active")
    if shell_matches_release "$active" "$repo" "$tag" "$commit" "$active_rev" ||
        { shell_ready "$previous" && shell_matches_release "$previous" "$repo" "$tag" "$commit" "$(shell_build_revision "$previous")"; }; then
        if [[ -n $mode ]]; then
            plan[action]=daily
        elif [[ -n $prepared ]]; then
            ensure_shell_valid "$prepared"
        fi
    elif [[ $mode == --noconfirm ]]; then
        plan[action]=merge
    else
        echo "Use Update → Caelestia to synchronize $tag." >&2
        [[ -z $mode ]] || return 1
    fi
}

# Called after package upgrades, even on the no-change and rollback paths.
# Preserve a manual candidate, including one staged while packages changed.
refresh_shell_state() {
    local active=$1 current
    if [[ $(readlink -e "$shell_config" || true) != "$active" ]]; then
        echo 'The active shell changed. Retry the update.' >&2
        return 1
    fi
    if [[ -L $shell_deploy/prepared ]]; then
        current=$(readlink -e "$shell_deploy/prepared") || return 1
        ensure_shell_valid "$current" || return 1
    fi
}

build_shell_base() {
    local repo=$1 scratch=$2 revision=$3 base=$4 release=$5
    local -a version=()
    if [[ -n $release ]]; then
        version=(-DVERSION="${release%% *}")
    fi
    if [[ ! -f "$scratch/source/.git" ]]; then
        git -C "$repo" worktree add --detach "$scratch/source" "$revision"
    fi
    cmake -S "$scratch/source" -B "$scratch/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$base" -DINSTALL_QSCONFDIR=. \
        -DINSTALL_QMLDIR=build/qml -DINSTALL_LIBDIR=build/lib "${version[@]}"
    cmake --build "$scratch/build" --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-4}"
    cmake --install "$scratch/build"
}

apply_shell_overrides() {
    local repo=$1 base=$2 scratch=$3 revision=$4
    local -n overlay_path=$5
    local -a overrides=()
    check_dashboard_overrides "$repo" "$base" || exit 1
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
        overlay_path=$(mktemp -d "$shell_deploy/releases/${revision:0:12}.overrides.XXXXXXXX")
        cp -a --reflink=auto -- "$base/." "$overlay_path"
        (cd -- "$shell_overrides" && cp -L --parents -- "${overrides[@]}" "$overlay_path")
        printf '%s\n' "${base##*/}" > "$overlay_path/.base-build"
    fi
}

# The caller holds activation.lock until publication has been recorded.
publish_validated_build() {
    local -n plan=$1
    local repo=$2 branch=$3 revision=$4 daily_revision=$5 release=$6 package_state=$7 new_base=$8
    local active=${plan[active]} upstream_release=${plan[release]} action=${plan[action]} mode=${plan[mode]}
    if [[ $(readlink -e "$shell_config" || true) != "$active" ||
        $(readlink -e "$shell_deploy/prepared" || true) != "${plan[prepared]}" ]]; then
        echo 'Deployment changed during preparation. Retry.' >&2
        exit 1
    fi
    recheck_shell_startup "$release" "$package_state" || exit 1
    if [[ -n "$upstream_release" && ! -f "$release/.upstream-release" ]]; then
        printf '%s\n' "$upstream_release" > "$release/.upstream-release"
    fi
    if [[ -n "$daily_revision" ]]; then
        publish_daily "$daily_revision" "$revision"
    fi
    if [[ $action == daily ]]; then
        if [[ $(git -C "$repo" branch --show-current) == "$branch" && -z $(git -C "$repo" status --porcelain) ]] &&
            git -C "$repo" merge-base --is-ancestor HEAD "$revision"; then
            git -C "$repo" merge --ff-only "$revision"
        fi
    fi
    if [[ -n $new_base && $release != "$new_base" ]]; then
        touch "$new_base/.overlay-base"
    fi
    publish_shell "$release" "$mode" || exit 1
}

# A transaction owns its temporary worktree and unpublished directories.
prepare_shell() (
    local repo=$1 branch=$2 release_tag=$3 release_revision=$4 mode=$5
    local -A target=()
    local active action revision daily_revision="" upstream_release base="" new_base="" new_overlay="" release scratch package_state
    mkdir -p -- "$shell_deploy/releases"
    exec {publish_lock}>"$shell_deploy/activation.lock"
    flock "$publish_lock"
    resolve_shell_target target "$@"
    action=${target[action]}
    active=${target[active]}
    upstream_release=${target[release]}
    [[ $action != stop ]] || return 0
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

    case $action in
        daily|merge|install) revision=$(fetch_daily "$repo" "$branch") ;;
        overlay|rebuild) revision=${target[revision]}; base=${target[base]:-} ;;
    esac
    if [[ $action == install ]] && ! git -C "$repo" merge-base --is-ancestor "$release_revision" "$revision"; then
        upstream_release=$(previous_daily_release "$repo" "$revision" "$release_tag")
        echo "Using ${upstream_release%% *} until daily includes $release_tag."
    elif [[ $action == merge ]]; then
        daily_revision=$revision
        git -C "$repo" worktree add --detach "$scratch/source" "$daily_revision"
        merge_official_main "$scratch/source" "$release_revision" "$release_tag"
        revision=$(git -C "$scratch/source" rev-parse --verify HEAD)
    fi

    if [[ $mode == --noconfirm ]]; then
        if [[ $action == daily ]]; then
            run_package_update routine
        else
            run_package_update
        fi
        flock "$publish_lock"
        refresh_shell_state "$active"
        [[ ! -L $shell_deploy/prepared ]] || return 0
        flock -u "$publish_lock"
    fi
    if [[ $action == daily ]]; then
        local active_revision
        active_revision=$(shell_build_revision "$active")
        if [[ $mode == --daily || -f $shell_deploy/rollback ]]; then
            printf 'Active: %s (%s)\nAvailable: %s (%s)\n' "${active_revision:0:12}" \
                "$(cat "$active/.upstream-release" 2>/dev/null || echo legacy)" "${revision:0:12}" "$release_tag"
        fi
        if [[ $mode == --noconfirm && -f $shell_deploy/rollback ]]; then
            printf 'Rolled back from: %s. Retry with caelestia-shell-update --daily.\n' "$(<"$shell_deploy/rollback")"
            return 0
        fi
        [[ $revision != "$active_revision" ]] || return 0
        if [[ -n ${target[prepared]} ]]; then
            echo 'Activate your pending build before preparing daily.'
            return 0
        fi
        if ! git -C "$repo" merge-base --is-ancestor "$active_revision" "$revision" ||
            ! git -C "$repo" merge-base --is-ancestor "$release_revision" "$revision"; then
            echo 'Published daily is behind or diverged. Keeping the active build.' >&2
            return 1
        fi
    fi
    package_state=$(shell_package_state)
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
        new_base=$(mktemp -d "$shell_deploy/releases/${revision:0:12}.XXXXXXXX")
        base=$new_base
        if [[ $action != daily ]] || ! reuse_shell_native "$repo" "$active" "$revision" "$base"; then
            build_shell_base "$repo" "$scratch" "$revision" "$base" "$upstream_release"
        fi
        printf '%s\n' "$revision" > "$base/.revision"
    fi
    if ! shell_ready "$base"; then
        printf 'The prepared shell is missing its native modules.\n' >&2
        exit 1
    fi

    apply_shell_overrides "$repo" "$base" "$scratch" "$revision" new_overlay
    release=${new_overlay:-$base}
    if [[ -z $new_overlay && $mode == --apply-overrides && $base == "${target[prepared]:-$active}" ]]; then
        printf 'No override files in %s.\n' "$shell_overrides"
        return 0
    fi

    flock "$publish_lock"
    target[release]=$upstream_release
    publish_validated_build target "$repo" "$branch" "$revision" "$daily_revision" "$release" "$package_state" "$new_base"
    new_base=""
    new_overlay=""
    if [[ "$mode" == --noconfirm ]]; then
        flock -u "$publish_lock"
        activate_shell_update "$release"
    fi
)

stop_shell() {
    if [[ -f /usr/share/caelestia/components/caelestia-cli.ini ]]; then
        /usr/bin/caelestia shell stop
    else
        /usr/bin/caelestia shell -k
    fi
}

start_shell() (
    local target=$1
    link_shell_manifest || echo "Could not expose shell version to the CLI." >&2
    export QML_IMPORT_PATH="$target/build/qml"
    export QML2_IMPORT_PATH="$target/build/qml"
    export CAELESTIA_LIB_DIR="$target/build/lib"
    export XDG_DATA_DIRS="$target/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    qs -c caelestia -n -d || exit $?
    timeout 3 qs -c caelestia ipc show >/dev/null
)

# Protect all reachable native bases, including those behind an overlay.
prune_shell_builds() (
    local directory="$shell_deploy/releases" link path ref revision
    local -A keep=()
    local -a obsolete=()
    exec {prune_lock}>"$shell_deploy/update.lock"
    flock -n "$prune_lock" || exit 0
    for link in "$shell_config" "$shell_deploy/previous" "$shell_deploy/prepared"; do
        [[ -L $link || -e $link ]] || continue
        path=$(readlink -e "$link") || exit 1
        while [[ -z ${keep[$path]:-} ]]; do
            [[ ${path%/*} == "$directory" ]] || exit 1
            keep[$path]=1
            [[ -f $path/.base-build ]] || break
            ref=$(<"$path/.base-build")
            [[ $ref =~ ^[[:xdigit:]]{12}\.[[:alnum:]]{8}$ ]] || exit 1
            path="$directory/$ref"
            [[ -d $path && ! -L $path ]] || exit 1
        done
    done
    for path in "$directory"/*; do
        [[ -z ${keep[$path]:-} && ! -L $path && ( -f $path/.startup-checked || -f $path/.overlay-base ) ]] || continue
        [[ ${path##*/} =~ ^[[:xdigit:]]{12}\.(overrides\.)?[[:alnum:]]{8}$ ]] || continue
        revision=$(shell_build_revision "$path") || continue
        [[ ${path##*/} == "${revision:0:12}."* ]] || continue
        shell_ready "$path" || continue
        obsolete+=("$path")
    done
    (( ${#obsolete[@]} )) || exit 0
    printf 'Unreferenced shell build: %s\n' "${obsolete[@]}"
    [[ ${1:-} == --preview ]] || rm -rf --one-file-system -- "${obsolete[@]}"
)

check_dashboard_overrides() {
    local repo=$1 base=$2 baseline hash file actual
    local record="$shell_overrides/dashboard-baseline"
    [[ -f $record ]] || return 0
    while read -r baseline hash file; do
        [[ -f "$shell_overrides/$file" ]] || continue
        actual=$(sha256sum < "$base/$file") || return 1
        if [[ ${actual%% *} != "$hash" ]]; then
            printf 'Review %s before applying your dashboard override (base %s).\n' "$file" "$baseline" >&2
            git -C "$repo" show "$baseline:$file" | diff -u - "$base/$file" >&2 || true
            printf 'Reconcile both files, then update %s with the reviewed revision and SHA-256.\n' "$record" >&2
            return 1
        fi
    done < "$record"
}

# Daily-only QML or menu changes can share the installed native modules.
reuse_shell_native() {
    local repo=$1 active=$2 target=$3 dest=$4 from path changes
    local base=$active
    local -a interface_files=()
    if [[ -f $active/.base-build ]]; then
        base="$shell_deploy/releases/$(<"$active/.base-build")"
    fi
    [[ ! -e $base/.local-changes ]] || return 1
    from=$(shell_build_revision "$base") || return 1
    shell_ready "$base" || return 1
    changes=$(git -C "$repo" diff --no-renames --name-only "$from" "$target") || return 1
    while IFS= read -r path; do
        case "$path" in
            modules/*.qml|modules/*.js|services/*.qml|components/*.qml|assets/menu/bin/*|assets/menu/menu.jsonc) ;;
            ''|docs/*|tests/*|.github/*) continue ;;
            *.md|*.markdown) [[ $path != */* ]] || return 1; continue ;;
            *) return 1 ;;
        esac
        [[ -f $base/$path && ! -L $base/$path ]] || return 1
        [[ $(git -C "$repo" ls-tree "$target" -- "$path") =~ ^100(644|755)[[:space:]] ]] || return 1
        interface_files+=("$path")
    done <<< "$changes"
    cp -a --reflink=auto "$base/." "$dest/" || exit 1
    for path in "${interface_files[@]}"; do
        git -C "$repo" show "$target:$path" > "$dest/$path" || exit 1
        if [[ $path == assets/menu/bin/* ]]; then
            chmod 755 "$dest/$path" || exit 1
        fi
    done
    local manifest="$dest/share/caelestia/components/caelestia-shell.ini" revision
    if [[ -f $manifest ]]; then
        revision=$(git -C "$repo" rev-parse --verify "$target^{commit}") || return 1
        sed -i "s/^GitRevision=.*/GitRevision=$revision/" "$manifest" || exit 1
    fi
    rm -f "$dest/.startup-checked" "$dest/.packages"
    printf 'Reusing native modules for daily changes.\n'
}
