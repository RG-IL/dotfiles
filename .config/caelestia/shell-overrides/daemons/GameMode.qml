import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.State
import qs.services

Scope {
    id: root

    function applyGameMode(): void {
        Hypr.extras.applyOptions(GlobalConfig.utilities.gameMode.options);
    }

    function syncState(enableDisable: bool): void {
        if (RuntimeState.gameMode) {
            root.applyGameMode();
            if (GlobalConfig.utilities.toasts.gameModeChanged)
                Toaster.toast(Tr.tr("Game mode enabled"), Tr.tr("Disabled Hyprland animations, blur, gaps and shadows"), "gamepad");
        } else if (enableDisable) {
            Hypr.extras.message("reload");
            if (GlobalConfig.utilities.toasts.gameModeChanged)
                Toaster.toast(Tr.tr("Game mode disabled"), Tr.tr("Hyprland settings restored"), "gamepad");
        }
    }

    // Steam writes a burst of process events for each native or Proton launch.
    // Watch for changes only. The live launcher, not the log contents, determines state.
    property bool steamRunning: false
    property bool enabledBySteam: false

    FileView {
        path: Quickshell.env("HOME") + "/.local/share/Steam/logs/gameprocess_log.txt"
        watchChanges: true
        preload: false
        printErrors: false
        onFileChanged: steamCheck.restart()
    }

    Timer {
        id: steamCheck
        interval: 350
        onTriggered: {
            if (steamProbe.running)
                restart();
            else
                steamProbe.running = true;
        }
    }

    Process {
        id: steamProbe
        command: ["pgrep", "-u", Quickshell.env("USER"), "-f", "^(.*/)?reaper SteamLaunch AppId=[0-9]+( |$)"]
        onExited: code => {
            if (code !== 0 && code !== 1)
                return;
            const running = code === 0;
            if (running === root.steamRunning)
                return;
            root.steamRunning = running;
            if (running && !RuntimeState.gameMode) {
                root.enabledBySteam = true;
                RuntimeState.gameMode = true;
            } else if (!running && root.enabledBySteam) {
                root.enabledBySteam = false;
                RuntimeState.gameMode = false;
            }
        }
    }

    Component.onCompleted: {
        syncState(false);
        steamCheck.start();
    }

    Connections {
        function onGameModeChanged(): void {
            if (!RuntimeState.gameMode)
                root.enabledBySteam = false;
            root.syncState(true);
        }

        target: RuntimeState
    }

    Connections {
        function onConfigReloaded(): void {
            if (RuntimeState.gameMode)
                root.applyGameMode();
        }

        target: Hypr
    }

    InternalIpc.Handler {
        function isEnabled(): bool {
            return RuntimeState.gameMode;
        }

        function toggle(): void {
            RuntimeState.gameMode = !RuntimeState.gameMode;
        }

        function enable(): void {
            RuntimeState.gameMode = true;
        }

        function disable(): void {
            RuntimeState.gameMode = false;
        }

        target: "gameMode"
    }
}
