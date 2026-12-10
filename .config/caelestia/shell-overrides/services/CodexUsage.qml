// Distributed under the GNU General Public License, version 3.
// See ../LICENSE in the shell-overrides source directory.

pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var windows: []

    property int nextRequestId: 0
    property int pendingId: 0

    function requestLimits(): void {
        if (!codex.running) {
            codex.running = true;
            return;
        }
        if (!codex.ready || root.pendingId !== 0)
            return;

        const id = ++root.nextRequestId;
        root.pendingId = id;
        codex.send({
            id: id,
            method: "account/rateLimits/read",
            params: { excludeResetCreditDetails: true }
        });
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.requestLimits()
    }

    Process {
        id: codex

        property bool ready: false

        command: ["codex", "app-server"]
        workingDirectory: Quickshell.env("HOME")
        stdinEnabled: true

        function send(message: var): void {
            write(JSON.stringify(message) + "\n");
        }

        onStarted: {
            ready = false;
            send({
                id: 0,
                method: "initialize",
                params: { clientInfo: { name: "caelestia_codex_limits", version: "1.0" } }
            });
        }

        onExited: {
            ready = false;
            root.pendingId = 0;
        }

        stdout: SplitParser {
            onRead: line => {
                let message;
                try {
                    message = JSON.parse(line);
                } catch (error) {
                    return;
                }

                if (message?.id === 0 && message.result) {
                    codex.ready = true;
                    codex.send({ method: "initialized" });
                    root.requestLimits();
                } else if (message?.id !== undefined && message.id === root.pendingId) {
                    root.pendingId = 0;
                    const limits = message.result?.rateLimitsByLimitId?.codex ?? message.result?.rateLimits;
                    if (limits)
                        root.windows = [limits.primary, limits.secondary].filter(window => Number.isFinite(window?.usedPercent));
                }
            }
        }
    }
}
