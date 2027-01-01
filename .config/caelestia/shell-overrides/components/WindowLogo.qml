pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.impl as ControlsImpl
import Qt5Compat.GraphicalEffects as Effects
import Quickshell
import qs.services
import qs.utils

MaterialIcon {
    id: root

    required property var client
    required property color iconColour
    readonly property string appClass: client?.class ?? ""
    readonly property var entry: {
        // Zen generates a hidden desktop entry with a per-profile UUID. Match
        // the installed launcher by host even before Hyprland applies its tag.
        const apps = DesktopEntries.applications.values;
        const nativeEntry = DesktopEntries.heuristicLookup(appClass);
        const tag = client?.tags?.find(t => t.startsWith("caelweb-"));
        const args = nativeEntry?.command ?? [];
        const index = args.indexOf("-new-window");
        const site = tag?.slice(8) || (appClass.startsWith("zen.webapp-") && index >= 0 ? host(args[index + 1]) : "");
        if (site)
            return apps.find(app => app.command[1] === "webapp" && host(app.command[2]) === site) ?? nativeEntry;
        return nativeEntry;
    }
    readonly property string mark: {
        const id = entry?.id.toLowerCase();
        if (appClass === "com.t3tools.T3Code")
            return "codex";
        if (appClass === "steam_app_250900" || appClass === "Binding of Isaac: Rebirth")
            return "isaac";
        if (appClass === "com.mitchellh.ghostty" || entry?.icon === "com.mitchellh.ghostty")
            return "ghostty";
        return ["codex", "zen", "helium", "youtube", "drive", "github", "gmail", "whatsapp"].includes(id) ? id : "";
    }

    function host(url: string): string {
        return /^https?:\/\/([^/:?#]+)/i.exec(url)?.[1].toLowerCase() ?? "";
    }

    grade: 0
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    text: Icons.getAppCategoryIcon(appClass, "desktop_windows")
    color: appLogo.status === Image.Ready ? "transparent" : iconColour

    // Measure opaque artwork once per source so tray padding does not shrink logos.
    Canvas {
        id: artwork

        visible: false
        width: 48
        height: 48
        property real coverage: 0.875
        readonly property string url: available && !root.mark && !appLogo.isSteamTray ? appLogo.source.toString() : ""
        property string previousUrl

        onUrlChanged: {
            if (previousUrl)
                unloadImage(previousUrl);
            previousUrl = url;
            coverage = 0.875;
            if (url)
                loadImage(url, Qt.size(width, height));
        }

        onImageLoaded: {
            if (!url || !isImageLoaded(url) || !Window.window)
                return;

            // Theme pixmaps carry the integer screen scale. The canvas uses
            // the window's fractional scale, and file SVGs have no extra scale.
            const pixmapScale = url.startsWith("image://icon/") ? Screen.devicePixelRatio : 1;
            const size = width * pixmapScale / Window.window.devicePixelRatio;
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.drawImage(url, 0, 0, size, size);
            const pixels = ctx.getImageData(0, 0, width, height).data;
            let left = width, right = -1, top = height, bottom = -1;
            for (let y = 0; y < height; ++y) {
                for (let x = 0; x < width; ++x) {
                    if (pixels[(y * width + x) * 4 + 3] < 96)
                        continue;
                    left = Math.min(left, x);
                    right = Math.max(right, x);
                    top = Math.min(top, y);
                    bottom = Math.max(bottom, y);
                }
            }
            if (right >= left)
                coverage = Math.max(0.55, (Math.max(right - left, bottom - top) + 1) / width);
        }
    }

    ControlsImpl.IconImage {
        id: appLogo

        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        // Papirus draws the Steam disc in the middle 16 of 24 pixels.
        readonly property bool isSteamTray: icon === "steam" && symbol !== ""
        // Round both axes together in physical pixels at fractional display scales.
        readonly property real pixelRatio: Window.window?.devicePixelRatio ?? 1
        readonly property real targetSize: root.height * (isSteamTray ? 0.75 * 24 / 16 : root.mark ? 0.96 : 0.86 / artwork.coverage)
        readonly property int pixelSize: Math.round(targetSize * pixelRatio)
        width: pixelSize / pixelRatio
        height: width
        fillMode: Image.PreserveAspectFit
        sourceSize: Qt.size(width * 2, width * 2)
        asynchronous: true
        readonly property string icon: {
            const steamGame = /^steam_app_(\d+)$/.exec(root.appClass);
            if (steamGame)
                return "steam_icon_" + steamGame[1];
            return root.entry?.icon || root.appClass;
        }
        readonly property string symbol: {
            if (root.mark)
                return "file://" + Paths.config + "/" + root.mark + "-mark.svg";
            const aliases = {
                "steam": "steam_tray_mono",
                "kdeconnect": "kdeconnect-tray-symbolic",
                "spotify-client": "spotify-indicator",
                "org.xfce.thunar": "system-file-manager-symbolic",
                "proton-vpn-logo": "protonvpn-tray",
                "vlc": "vlc-panel"
            };
            if (!icon || icon.startsWith("/"))
                return "";
            return Quickshell.iconPath(aliases[icon] ?? icon + "-symbolic", true);
        }

        source: {
            if (symbol)
                return symbol;
            if (icon.startsWith("/"))
                return "file://" + icon;
            return Quickshell.iconPath(icon, true) || Quickshell.iconPath(root.appClass.toLowerCase(), true);
        }

        // Keep effects off the image layer when LazyListView detaches the icon.
        visible: !!symbol
        color: symbol ? root.iconColour : "transparent"
    }

    Loader {
        anchors.fill: appLogo
        active: !appLogo.symbol && appLogo.status === Image.Ready

        sourceComponent: Effects.Colorize {
            source: appLogo
            saturation: 0
            lightness: root.iconColour.hslLightness > 0.5 ? 0.42 : -0.42
        }
    }
}
