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

    function refresh(): void {
        if (request.running)
            return;

        request.received = false;
        request.stdinEnabled = true;
        request.running = true;
    }

    Timer {
        interval: 60_000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Process {
        id: request

        property bool received: false

        command: ["timeout", "--kill-after=2s", "15s", "codex", "app-server"]
        workingDirectory: Quickshell.env("HOME")

        function send(message: var): void {
            write(JSON.stringify(message) + "\n");
        }

        onStarted: send({
            id: 0,
            method: "initialize",
            params: { clientInfo: { name: "caelestia_codex_limits", version: "1.0" } }
        })
        onExited: {
            if (!received)
                root.windows = [];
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
                    request.send({ method: "initialized" });
                    request.send({ id: 1, method: "account/rateLimits/read" });
                } else if (message?.id === 0 || message?.id === 1) {
                    const limits = message.result?.rateLimitsByLimitId?.codex ?? message.result?.rateLimits;
                    if (limits) {
                        root.windows = [limits.primary, limits.secondary].filter(window => Number.isFinite(window?.usedPercent));
                        request.received = true;
                    }
                    request.stdinEnabled = false;
                }
            }
        }
    }
}
