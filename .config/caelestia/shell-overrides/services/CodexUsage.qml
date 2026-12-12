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

    property bool stale: false
    property int retryDelay: 5000

    function retry(): void {
        deadline.stop();
        pendingId = 0;
        stale = true;
        polling.interval = retryDelay;
        retryDelay = Math.min(60000, retryDelay * 2);
        polling.restart();
    }

    property int nextRequestId: 0
    property int pendingId: 0

    function requestLimits(): void {
        if (deadline.running)
            return;
        if (!codex.running) {
            deadline.start();
            codex.running = true;
            return;
        }
        if (!codex.ready || root.pendingId !== 0)
            return;

        const id = ++root.nextRequestId;
        root.pendingId = id;
        deadline.restart();
        codex.send({
            id: id,
            method: "account/rateLimits/read",
            params: { excludeResetCreditDetails: true }
        });
    }

    Timer {
        id: deadline

        interval: 15000
        onTriggered: {
            codex.ready = false;
            root.retry();
            codex.running = false;
        }
    }

    Component.onCompleted: requestLimits()

    Timer {
        id: polling

        interval: 5000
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
            if (deadline.running)
                root.retry();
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
                    if (!deadline.running)
                        return;
                    deadline.stop();
                    codex.ready = true;
                    codex.send({ method: "initialized" });
                    root.requestLimits();
                } else if (root.pendingId !== 0 && message?.id === root.pendingId) {
                    deadline.stop();
                    root.pendingId = 0;
                    const limits = message.result?.rateLimitsByLimitId?.codex ?? message.result?.rateLimits;
                    const valid = [limits?.primary, limits?.secondary].filter(window => Number.isFinite(window?.usedPercent));
                    if (!valid.length) {
                        root.retry();
                        return;
                    }
                    root.windows = valid;
                    root.stale = false;
                    root.retryDelay = 5000;
                    polling.interval = 5000;
                    polling.restart();
                }
            }
        }
    }
}
