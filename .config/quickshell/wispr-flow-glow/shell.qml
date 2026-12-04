import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    readonly property string logPath: (Quickshell.env("XDG_CACHE_HOME")
        || Quickshell.env("HOME") + "/.cache") + "/wispr-flow/launcher.log"
    readonly property string indicatorPath: (Quickshell.env("XDG_DATA_HOME")
        || Quickshell.env("HOME") + "/.local/share") + "/superwhisper/app/current/bin/superwhisper-indicator"
    property string phase: "idle"
    property real level: 0
    property real bass: 0
    property var waveform: [2, 2, 2, 2, 2, 2]
    property bool nativeReady: false
    property bool refreshTheme: false

    function writeState() {
        if (!nativeReady)
            return;
        nativeIndicator.write(JSON.stringify({
            style: "edgeGlow",
            visible: phase !== "idle",
            phase: phase,
            title: phase === "recording" ? "Recording" : "Transcribing",
            level: level,
            bass: bass,
            waveform: waveform
        }) + "\n");
    }

    function reloadThemeWhenIdle() {
        if (phase !== "idle" || !refreshTheme || !nativeReady)
            return;
        refreshTheme = false;
        nativeReady = false;
        // EOF shuts down the native renderer and its private bus cleanly.
        nativeIndicator.stdinEnabled = false;
        restartIndicator.restart();
    }

    onPhaseChanged: {
        if (phase === "recording" && !nativeIndicator.running)
            nativeIndicator.running = true;
        if (phase !== "recording") {
            level = 0;
            bass = 0;
            waveform = [2, 2, 2, 2, 2, 2];
        }
        writeState();
        reloadThemeWhenIdle();
    }

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
              + "/omarchy/current/theme/colors.toml"
        watchChanges: true
        onFileChanged: {
            reload();
            root.refreshTheme = true;
            root.reloadThemeWhenIdle();
        }
    }

    Process {
        id: nativeIndicator
        command: ["/usr/bin/dbus-run-session", "--config-file=" + Quickshell.shellDir + "/indicator-bus.conf",
                  "--", root.indicatorPath]
        environment: ({ GTK_A11Y: "none" })
        running: true
        stdinEnabled: true
        onStarted: {
            root.nativeReady = true;
            root.writeState();
        }
        onExited: root.nativeReady = false
    }

    Timer {
        id: restartIndicator
        interval: 120
        repeat: true
        onTriggered: {
            if (nativeIndicator.running)
                return;
            stop();
            nativeIndicator.stdinEnabled = true;
            nativeIndicator.running = true;
        }
    }

    Process {
        command: ["/usr/bin/tail", "-n", "0", "-F", "-s", "0.1", "--", root.logPath]
        running: true
        stdout: SplitParser {
            onRead: line => {
                const state = /^\d{2}:\d{2}:\d{2}\.\d+\s+› updateDictationStatus: ([a-z_]+)/.exec(line);
                if (state) {
                    if (state[1] === "listening")
                        root.phase = "recording";
                    else if (state[1] === "processing" || (state[1] === "stopping" && root.phase !== "idle"))
                        root.phase = "processing";
                    else
                        root.phase = "idle";
                } else if (line.startsWith("--- Wispr Flow Launcher Start")) {
                    root.phase = "idle";
                }
            }
        }
        onExited: root.phase = "idle"
    }

    Process {
        command: ["/usr/bin/python3", Quickshell.shellDir + "/meter.py"]
        running: root.phase === "recording"
        stdout: SplitParser {
            onRead: line => {
                const values = line.split(" ").map(Number);
                if (root.phase !== "recording" || values.length !== 2 || !values.every(Number.isFinite))
                    return;
                root.level = values[0];
                root.bass = values[1];
                root.waveform = [...root.waveform.slice(1), 2 + 12 * root.level];
                root.writeState();
            }
        }
    }

    Process {
        id: appCheck
        command: ["/usr/bin/pgrep", "-x", "wispr-flow"]
        stdout: StdioCollector {}
        onExited: code => {
            if (code !== 0)
                root.phase = "idle";
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.phase !== "idle"
        onTriggered: appCheck.running = true
    }
}
