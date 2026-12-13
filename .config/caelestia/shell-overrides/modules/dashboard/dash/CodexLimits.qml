// Distributed under the GNU General Public License, version 3.
// See ../../../LICENSE in the shell-overrides source directory.

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    anchors.fill: parent
    implicitWidth: layout.implicitWidth + 2 * Tokens.padding.large
    implicitHeight: layout.implicitHeight + 2 * Tokens.padding.medium

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
        enabled: root.visible
    }

    Row {
        id: layout

        anchors.centerIn: parent
        spacing: Tokens.spacing.large

        UsageGauge {
            id: fiveHour

            accessibleLabel: Tr.tr("Codex 5-hour limit")
            durationMinutes: 300
            accent: Colours.palette.m3primary
            blockedBy: weekly.exhausted ? weekly.quota : null
        }

        UsageGauge {
            id: weekly

            accessibleLabel: Tr.tr("Codex weekly limit")
            durationMinutes: 10080
            accent: Colours.palette.m3tertiary
        }
    }

    component UsageGauge: CircularProgress {
        id: gauge

        required property string accessibleLabel
        required property int durationMinutes
        required property color accent

        // A spent weekly limit blocks Codex entirely, so a gauge can report no usage left
        // and count down to the weekly reset instead of its own window.
        property var blockedBy: null

        readonly property var quota: CodexUsage.windows.find(window => window.windowDurationMins === durationMinutes)
        readonly property bool blocked: blockedBy !== null
        readonly property real remainingUsage: quota ? (blocked ? 0 : Math.max(0, Math.min(1, 1 - quota.usedPercent / 100))) : 0
        readonly property bool exhausted: !!quota && remainingUsage <= 0
        readonly property var resetQuota: blocked ? blockedBy : quota
        readonly property bool hasReset: Number.isFinite(resetQuota?.resetsAt)
        readonly property real secondsLeft: hasReset ? Math.max(0, resetQuota.resetsAt - clock.date.getTime() / 1000) : 0
        readonly property int minutesLeft: Math.ceil(secondsLeft / 60)
        readonly property int resetWindowMins: blocked ? blockedBy.windowDurationMins : durationMinutes
        readonly property bool fullResetWindow: remainingUsage === 1 && hasReset && minutesLeft >= durationMinutes
        readonly property real memoryLabelHeight: Math.ceil(memoryLabelMetrics.height)

        implicitSize: usage.implicitHeight + memoryLabelHeight + thickness + Tokens.padding.largeIncreased * 2
        startAngle: -225
        sweepAngle: 270
        hasEndIndicator: !!quota && remainingUsage > 0
        fgColour: remainingUsage > 0 ? accent : bgColour
        value: remainingUsage

        Accessible.role: Accessible.Grouping
        Accessible.name: accessibleLabel
        Accessible.description: {
            if (!quota)
                return Tr.tr("Usage unavailable");
            if (CodexUsage.stale)
                return Tr.tr("Cached usage, refresh delayed");
            if (!hasReset)
                return Tr.tr("%1 left, reset time unavailable").arg(usage.text);
            if (fullResetWindow)
                return Tr.tr("%1 left, full reset window").arg(usage.text);
            return Tr.tr("%1 left, %2 until reset").arg(usage.text).arg(countdown.text);
        }

        function resetText(): string {
            if (CodexUsage.stale)
                return Tr.tr("Stale");
            if (!hasReset)
                return "—";
            if (fullResetWindow)
                return Tr.tr("Full");

            const hours = Math.floor(minutesLeft / 60);
            if (hours >= 24)
                return Tr.tr("%1d %2h").arg(Math.floor(hours / 24)).arg(String(hours % 24).padStart(2, "0"));
            if (hours > 0)
                return Tr.tr("%1h %2m").arg(hours).arg(String(minutesLeft % 60).padStart(2, "0"));
            return Tr.tr("%1m").arg(minutesLeft);
        }

        FontMetrics {
            id: memoryLabelMetrics

            font: Tokens.font.body.small
        }

        StyledText {
            id: usage

            anchors.centerIn: parent
            anchors.verticalCenterOffset: Tokens.padding.extraSmall - gauge.memoryLabelHeight / 2
            text: gauge.quota ? Strings.percentOne(gauge.remainingUsage) : "—"
            font: Tokens.font.title.builders.large.width(90).build()
            color: gauge.quota ? gauge.accent : Colours.palette.m3onSurfaceVariant
            Accessible.ignored: true
        }

        StyledText {
            id: countdown

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: usage.bottom
            text: gauge.resetText()
            font: Tokens.font.mono.small
            color: Colours.palette.m3onSurfaceVariant
            Accessible.ignored: true
        }

        StyledRect {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.padding.extraSmall
            width: gauge.size * 0.6
            height: Tokens.padding.extraSmall + 1
            radius: height / 2
            color: gauge.bgColour

            StyledRect {
                width: parent.width * Math.min(1, gauge.secondsLeft / (gauge.resetWindowMins * 60))
                height: parent.height
                radius: height / 2
                color: gauge.accent
            }
        }
    }
}
