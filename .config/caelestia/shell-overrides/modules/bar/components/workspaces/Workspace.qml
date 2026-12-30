pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import M3Shapes
import Caelestia.Components
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import Quickshell.Widgets
import Qt5Compat.GraphicalEffects as Effects
import qs.services
import qs.utils

Item {
    id: root

    required property var modelData
    required property int index
    required property string activeWsAddress
    required property string ws
    required property HyprlandMonitor monitor

    required property int displayType
    required property bool showWindows
    required property var iconRules
    property string activeLabel
    property string occupiedLabel
    property string label

    // Wispr's transient pill signals dictation without taking an app icon slot.
    readonly property list<HyprlandToplevel> workspaceWindows: Hypr.toplevelsForWs(ws, GlobalConfig.bar.workspaces.ignoredTags)
    readonly property list<HyprlandToplevel> toplevels: workspaceWindows.filter(t => t.lastIpcObject?.initialTitle !== "Flow Status Indicator")
    readonly property bool dictating: workspaceWindows.length > toplevels.length
    readonly property bool isOccupied: toplevels.length > 0
    readonly property bool hasWindows: isOccupied && showWindows && Config.bar.workspaces.maxWindowIcons > 0
    readonly property bool focused: !!ws && activeWsAddress === ws
    readonly property list<int> focusedShapeList: [MaterialShape.Slanted, MaterialShape.Oval, MaterialShape.Pill, MaterialShape.Triangle, MaterialShape.Arrow, MaterialShape.Diamond, MaterialShape.Pentagon, MaterialShape.Gem, MaterialShape.VerySunny, MaterialShape.Sunny, MaterialShape.Cookie4Sided, MaterialShape.Cookie6Sided, MaterialShape.Cookie7Sided, MaterialShape.Cookie9Sided, MaterialShape.Cookie12Sided, MaterialShape.Clover4Leaf, MaterialShape.SoftBurst, MaterialShape.Ghostish]

    property color offMonitorColour: Colours.palette.outlineVariant
    readonly property bool onOtherMonitor: {
        if (Config.bar.workspaces.perMonitor)
            return false;
        const mon = Hypr.workspaceByAddress(ws)?.monitor;
        return !!(mon && mon !== monitor);
    }
    readonly property color fgColour: {
        if (onOtherMonitor)
            return offMonitorColour;
        if (focused || isOccupied || Config.bar.workspaces.occupiedBg)
            return Colours.palette.onSurface;
        return Colours.layer(Colours.palette.outlineVariant, 2);
    }

    function updateShape(): void {
        const shape = indicator.item as MaterialShape;
        if (!shape)
            return;

        if (focused)
            shape.shape = focusedShapeList[Math.floor(Math.random() * focusedShapeList.length)];
        else
            shape.shape = Qt.binding(() => isOccupied ? MaterialShape.Square : MaterialShape.Circle);
    }

    anchors.horizontalCenter: parent?.horizontalCenter
    LazyListView.preferredHeight: LazyListView.removing ? 0 : layout.implicitHeight + (hasWindows ? Tokens.padding.extraSmall : 0)
    LazyListView.visibleHeight: LazyListView.preferredHeight

    opacity: LazyListView.removing || LazyListView.adding ? 0 : 1

    onFocusedChanged: updateShape()
    Component.onCompleted: updateShape()

    Behavior on LazyListView.visibleHeight {
        Anim {}
    }

    Behavior on y {
        enabled: root.LazyListView.ready

        Anim {}
    }

    Behavior on opacity {
        Anim {
            type: Anim.DefaultEffects
        }
    }

    Component {
        id: shapeComponent

        MaterialShape {
            implicitSize: Tokens.sizes.bar.innerWidth - Tokens.padding.small

            color: root.fgColour
            scale: root.focused ? 2 / 3 : root.isOccupied ? 1 / 3 : 1 / 4

            animationEasing: Tokens.anim.expressiveDefaultSpatial
            animationDuration: Tokens.anim.durations.expressiveDefaultSpatial * Tokens.anim.durations.scale

            Behavior on color {
                CAnim {}
            }

            Behavior on scale {
                Anim {}
            }
        }
    }

    Component {
        id: textComponent

        StyledText {
            animate: true
            text: {
                if (root.focused) {
                    const label = root.activeLabel;
                    if (label)
                        return label;
                }

                if (root.focused || root.isOccupied) {
                    const label = root.occupiedLabel;
                    if (label)
                        return label;
                }

                const label = root.label;
                if (label)
                    return label;

                const ws = Hypr.workspaceByAddress(root.ws);
                const wsName = !ws || Number.isInteger(Number(root.ws)) ? root.ws : Hypr.trimWsName(ws.name)[0];

                const capitalisation = Config.bar.workspaces.capitalisation;
                if (capitalisation === BarWorkspaceCapitalisation.Upper)
                    return String(wsName).toUpperCase();
                else if (capitalisation === BarWorkspaceCapitalisation.Lower)
                    return String(wsName).toLowerCase();
                return wsName;
            }
            color: root.fgColour
            verticalAlignment: Qt.AlignVCenter
            font.family: Tokens.font.workspaces
        }
    }

    Component {
        id: iconComponent

        MaterialIcon {
            fill: 1
            grade: 25
            text: iconCacher.icon
            color: root.fgColour
            verticalAlignment: Qt.AlignVCenter

            WsIconCacher {
                id: iconCacher
            }
        }
    }

    Component {
        id: iconLoaderComponent

        Loader {
            sourceComponent: loaderIconCacher.icon ? iconComponent : textComponent

            WsIconCacher {
                id: loaderIconCacher
            }
        }
    }

    ColumnLayout {
        id: layout

        anchors.fill: parent
        spacing: 0

        Loader {
            id: indicator

            Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
            Layout.preferredHeight: Tokens.sizes.bar.innerWidth - Tokens.padding.small
            sourceComponent: {
                if (root.displayType === BarWorkspaceDisplay.Icons)
                    return iconLoaderComponent;
                if (root.displayType === BarWorkspaceDisplay.Text)
                    return textComponent;
                return shapeComponent;
            }

            onItemChanged: root.updateShape()
        }

        Loader {
            id: windows

            asynchronous: true

            Layout.fillWidth: true
            Layout.topMargin: -Tokens.spacing.extraSmall / 2
            Layout.preferredHeight: root.hasWindows && item ? (item as LazyListView).layoutHeight : 0

            visible: active
            active: root.showWindows && Config.bar.workspaces.maxWindowIcons > 0

            sourceComponent: LazyListView {
                spacing: 0
                implicitHeight: contentHeight
                cullDelegates: false
                removeDuration: Tokens.anim.durations.expressiveDefaultEffects

                model: ScriptModel {
                    values: {
                        const windows = root.toplevels;
                        const maxIcons = root.Config.bar.workspaces.maxWindowIcons;
                        return maxIcons > 0 ? windows.slice(0, maxIcons) : windows;
                    }
                }

                delegate: MaterialIcon {
                    id: win

                    required property var modelData
                    required property int index // Needed, LazyListView will fail to set it if it doesn't exist

                    readonly property string appClass: modelData.lastIpcObject.class ?? ""
                    readonly property bool isCodex: appClass === "com.t3tools.T3Code"
                    readonly property color iconColour: root.onOtherMonitor ? root.offMonitorColour : Colours.palette.onSurfaceVariant

                    grade: 0
                    horizontalAlignment: Text.AlignHCenter
                    text: Icons.getAppCategoryIcon(appClass, "terminal")
                    color: appLogo.status === Image.Ready ? "transparent" : iconColour

                    // Measure opaque artwork once per source so tray padding does not shrink logos.
                    Canvas {
                        id: artwork

                        visible: false
                        width: 48
                        height: 48
                        property real coverage: 0.875
                        readonly property string url: available && !appLogo.isSteamTray ? appLogo.source.toString() : ""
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

                    Image {
                        id: appLogo

                        anchors.centerIn: parent
                        anchors.alignWhenCentered: false
                        // Papirus draws the Steam disc in the middle 16 of 24 pixels.
                        readonly property bool isSteamTray: icon === "steam" && symbol !== ""
                        // Round both axes together in physical pixels at fractional display scales.
                        readonly property real pixelRatio: Window.window?.devicePixelRatio ?? 1
                        readonly property real targetSize: win.implicitHeight * (isSteamTray ? 0.75 * 24 / 16 : 0.82 / artwork.coverage)
                        readonly property int pixelSize: Math.round(targetSize * pixelRatio)
                        width: pixelSize / pixelRatio
                        height: width
                        fillMode: Image.PreserveAspectFit
                        sourceSize: Qt.size(width * 2, width * 2)
                        asynchronous: true
                        readonly property var entry: {
                            const tags = win.modelData.lastIpcObject.tags ?? [];
                            const site = tags.find(tag => tag.startsWith("caelweb-"))?.slice(8);
                            if (site) {
                                const webApp = DesktopEntries.applications.values.find(app =>
                                    app.command[1] === "webapp" && app.command[2]?.split("/")[2]?.split(":")[0].toLowerCase() === site);
                                if (webApp)
                                    return webApp;
                            }
                            return DesktopEntries.heuristicLookup(win.appClass);
                        }
                        readonly property string icon: {
                            const steamGame = /^steam_app_(\d+)$/.exec(win.appClass);
                            if (steamGame)
                                return "steam_icon_" + steamGame[1];
                            return entry?.icon || win.appClass;
                        }
                        readonly property string symbol: {
                            if (icon === "steam_icon_250900" || win.appClass === "Binding of Isaac: Rebirth")
                                return "file://" + Paths.config + "/isaac-mark.svg";
                            if (icon === "com.mitchellh.ghostty" || win.appClass === "com.mitchellh.ghostty")
                                return "file://" + Paths.config + "/ghostty-mark.svg";
                            const id = win.isCodex ? "codex" : entry?.id.toLowerCase();
                            if (["codex", "zen", "helium", "youtube", "drive", "github", "gmail"].includes(id))
                                return "file://" + Paths.config + "/" + id + "-mark.svg";

                            const aliases = {
                                "steam": "steam_tray_mono",
                                "kdeconnect": "kdeconnect-tray-symbolic",
                                "whatsapp": "whatsapp-tray",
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
                            return Quickshell.iconPath(icon, true) || Quickshell.iconPath(win.appClass.toLowerCase(), true);
                        }

                        layer.enabled: status === Image.Ready
                        layer.textureSize: Qt.size(pixelSize * 2, pixelSize * 2)
                        layer.smooth: true
                        layer.effect: symbol ? tint : monochrome

                        Component {
                            id: tint

                            Effects.ColorOverlay {
                                color: win.iconColour
                            }
                        }

                        Component {
                            id: monochrome

                            Effects.Colorize {
                                saturation: 0
                                lightness: win.iconColour.hslLightness > 0.5 ? 0.42 : -0.42
                            }
                        }
                    }

                    opacity: LazyListView.adding || LazyListView.removing ? 0 : 1

                    Behavior on opacity {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }

                    Behavior on y {
                        Anim {}
                    }
                }
            }
        }
    }

    component WsIconCacher: QtObject {
        id: cacher

        property string name
        readonly property string icon: Icons.matchIconRuleList(Hypr.trimWsName(name), root.iconRules)
        readonly property HyprlandWorkspace wsObj: Hypr.workspaceByAddress(root.ws) ?? null

        readonly property Connections conn: Connections {
            function onNameChanged(): void {
                cacher.updateName();
            }

            target: cacher.wsObj
        }

        function updateName(): void {
            if (wsObj)
                name = wsObj.name;
        }

        onWsObjChanged: updateName()
        Component.onCompleted: updateName()
    }
}
