#!/usr/bin/env bash
# Run the real launcher against a scripted Hyprland session and private Zen config.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp XDG_RUNTIME_DIR=$tmp XDG_CONFIG_HOME=$tmp HYPRLAND_INSTANCE_SIGNATURE=test
export PATH="$tmp/bin:/usr/bin"
mkdir -p "$tmp/bin" "$tmp/defaults/pref"
cp "$root/setup/zen/zen-youtube.js" "$tmp/defaults/pref/"
cp "$root/setup/zen/zen-youtube.cfg" "$tmp/"
sed "s|/opt/zen-browser-bin|$tmp|g" "$root/.config/caelestia/menu/bin/menu-launch" > "$tmp/launch"
cd "$tmp"
cat > bin/setsid <<'MOCK'
#!/bin/bash
[[ ! -e /proc/$$/fd/9 ]] || touch leaked
echo "$*" >> launches
MOCK
touch bin/zen-browser
ln -s /usr/bin/true bin/sleep
cat > bin/hyprctl <<'MOCK'
#!/bin/bash
set -eu
if [[ $1 == dispatch ]]; then
    echo "$2" >> dispatches
    case $(wc -l < dispatches) in
        1) exit 1 ;;
        2) echo 'dispatch failed' ;;
        3) touch tagged ;;
    esac
    exit 0
fi
[[ ! -e broken ]] || exit 1
n=$(<count)
echo $((n+1)) > count
if ((n == 4)); then exit 1; fi
echo '[{"class":"zen","address":"0x1","mapped":true,"title":"[caelweb-example.com] Old"}'
if ((n)); then
    # A second process must not acquire the lock while identification is pending.
    flock -n caelestia-webapp.lock true && touch unlocked
    echo ',{"class":"zen","address":"0x2","mapped":true,"initialTitle":"Zen Browser","title":"Example — Zen Browser"}'
    echo ',{"class":"zen","address":"0x3","mapped":true,"title":"[caelweb-other.com] Another launch"}'
fi
if [[ -e legacy && $n != 0 ]]; then
    id=1
    if ((n > 1)); then id=2; fi
    echo ',{"class":"zen","address":"0xac","mapped":true,"stableId":"'"$id"'","initialTitle":"about:blank#caelestia-webapp=https%3A%2F%2FExample.com%2Fa%3Fb%3Dc%26d%3De"}'
fi
if ((n >= 52)) && [[ ! -e unrelated ]]; then
    mapped=true title='[caelweb-example.com] Loading' tags='[]'
    if ((n == 52)); then mapped=false; fi
    if [[ -e dispatches ]]; then title='Example — Zen Browser'; fi
    if [[ -e tagged ]]; then tags='["caelweb-example.com"]'; touch verified; fi
    printf ',{"class":"zen","address":"0xab","mapped":%s,"title":"%s","tags":%s}' "$mapped" "$title" "$tags"
fi
echo ']'
MOCK
chmod +x bin/{hyprctl,setsid,zen-browser}
launch() {
    echo 0 > count
    bash launch webapp 'https://Example.com/a?b=c&d=e'
}
launch
[[ $(<launches) == 'zen-browser --blank-window about:blank#caelestia-webapp=https%3A%2F%2FExample.com%2Fa%3Fb%3Dc%26d%3De' ]]
[[ ! -e leaked && ! -e unlocked && -e verified && $(<count) == 57 ]]
[[ $(wc -l < dispatches) == 3 ]]
[[ $(grep -Fc "window = 'address:0xab', tag = '+caelweb-example.com'" dispatches) == 3 ]]
touch unrelated
launch
[[ $(wc -l < dispatches) == 3 && $(wc -l < launches) == 2 ]]
# A failed dispatch must not be retried on a different window at the same address.
touch legacy
: > dispatches
launch
[[ $(wc -l < dispatches) == 1 && $(<dispatches) == *address:0xac* ]]
touch broken
launch
unset HYPRLAND_INSTANCE_SIGNATURE
launch
[[ $(wc -l < launches) == 5 && ! -e leaked ]]
helper="$tmp/quickshell/caelestia/assets/menu/bin/menu-launch"
mkdir -p "$(dirname "$helper")"
printf '#!/bin/bash\necho "$@"\n' > "$helper"
chmod +x "$helper"
[[ $(bash launch webapp file:///tmp/test) == 'webapp file:///tmp/test' ]]
mv zen-youtube.cfg disabled
[[ $(bash launch webapp https://example.com) == 'webapp https://example.com' ]]
