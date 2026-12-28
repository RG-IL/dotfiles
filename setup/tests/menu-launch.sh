#!/usr/bin/env bash
# Exercise the launcher without opening Zen or touching real profiles.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp XDG_CONFIG_HOME=$tmp XDG_DATA_HOME=$tmp/data HYPRLAND_INSTANCE_SIGNATURE=test
export PATH="$tmp/bin:/usr/bin"
cd "$tmp"
mkdir -p bin defaults/pref 'zen/Test Profile/taskbartabs' data/applications
cp "$root/setup/zen/zen-youtube.js" defaults/pref/
sed "s|/opt/zen-browser-bin|$tmp|g" "$root/.config/caelestia/menu/bin/menu-launch" > launch
echo 'Default=Test Profile' > zen/installs.ini
export app_id=11111111-2222-3333-4444-555555555555
export pin="$tmp/data/applications/zen.webapp-$app_id.desktop"
cat > bin/setsid <<'MOCK'
#!/bin/bash
printf '%s\n' "$@" > args
if [[ $3 == caelestia ]]; then
    printf '[Desktop Entry]\nExec="zen" "-taskbar-tab" "%s" "-new-window" "https://example.com" "-profile" "%s" "-container" "0"\n' "$app_id" "$7" > "$pin"
fi
MOCK
touch bin/zen-browser
cat > bin/hyprctl <<'MOCK'
#!/bin/bash
if [[ $1 == dispatch ]]; then
    echo "$2" >> dispatches
else
    echo '[{"class":"zen","address":"0x1","mapped":true},{"class":"zen.webapp-'$app_id'","address":"0xab","mapped":true}]'
fi
MOCK
chmod +x bin/*
url='https://example.com/a?b=c&d=e'
bash launch webapp "$url"
diff -u <(printf '%s\n' zen-browser -taskbar-tab caelestia -new-window "$url" -profile "$tmp/zen/Test Profile" -container 0) args
grep -qx 'NoDisplay=true' "$pin"
grep -Fq "window = 'address:0xab', tag = '+caelweb-example.com'" dispatches

# Reuse the right container and leave an existing visible pin alone.
sed -i '/NoDisplay/d' "$pin"
echo '{"taskbarTabs":[{"id":"other","userContextId":7,"startUrl":"https://example.com"},{"id":"'$app_id'","userContextId":0,"startUrl":"https://example.com/"}]}' > 'zen/Test Profile/taskbartabs/taskbartabs.json'
bash launch webapp https://example.com/
[[ $(sed -n '3p' args) == "$app_id" && $(wc -l < dispatches) == 2 ]]
! grep -q NoDisplay "$pin" || exit 1

helper="$tmp/quickshell/caelestia/assets/menu/bin/menu-launch"
mkdir -p "$(dirname "$helper")"
printf '#!/bin/bash\necho "$@"\n' > "$helper"
chmod +x "$helper"
[[ $(bash launch webapp file:///tmp/test) == 'webapp file:///tmp/test' ]]
echo 'user_pref("browser.taskbarTabs.enabled", false);' > 'zen/Test Profile/prefs.js'
[[ $(bash launch webapp https://example.com) == 'webapp https://example.com' ]]
