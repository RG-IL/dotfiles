// Distributed under the GNU General Public License, version 3.
// See ../../../LICENSE in the shell-overrides source directory.

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    anchors.fill: parent
    implicitWidth: fiveHour.implicitWidth + layout.spacing + weekly.implicitWidth + 2 * Tokens.padding.large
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
            accent: Colours.palette.primary
            visible: !weekly.exhausted
            resetLabel: Tr.tr("5-hour")
        }

        UsageGauge {
            id: weekly

            accessibleLabel: Tr.tr("Codex weekly limit")
            resetLabel: Tr.tr("Weekly")
            durationMinutes: 10080
            accent: Colours.palette.tertiary
        }
    }

    component UsageGauge: CircularProgress {
        id: gauge

        required property string accessibleLabel
        required property int durationMinutes
        required property color accent
        required property string resetLabel

        readonly property var quota: CodexUsage.windows.find(window => window.windowDurationMins === durationMinutes)
        readonly property real remainingUsage: quota ? Math.max(0, Math.min(1, 1 - quota.usedPercent / 100)) : 0
        readonly property bool exhausted: !!quota && remainingUsage <= 0
        readonly property bool hasReset: Number.isFinite(quota?.resetsAt)
        readonly property real secondsLeft: hasReset ? Math.max(0, quota.resetsAt - clock.date.getTime() / 1000) : 0
        readonly property int minutesLeft: Math.ceil(secondsLeft / 60)
        readonly property real resetFraction: Math.min(1, secondsLeft / (durationMinutes * 60))
        readonly property bool countingDown: exhausted && hasReset && !CodexUsage.stale
        readonly property bool fullResetWindow: remainingUsage === 1 && hasReset && minutesLeft >= durationMinutes
        readonly property real memoryLabelHeight: Math.ceil(memoryLabelMetrics.height)

        FontMetrics {
            id: usageMetrics

            font: usage.font
        }

        implicitSize: Math.ceil(usageMetrics.height) + memoryLabelHeight + thickness + Tokens.padding.largeIncreased * 2
        startAngle: -225
        sweepAngle: 270
        hasEndIndicator: value > 0
        fgColour: value <= 0 ? bgColour : countingDown ? Colours.palette.error : accent
        value: countingDown ? resetFraction : remainingUsage

        Accessible.role: Accessible.Grouping
        Accessible.name: accessibleLabel
        Accessible.description: {
            if (!quota)
                return Tr.tr("Usage unavailable");
            if (CodexUsage.stale)
                return Tr.tr("Cached usage, refresh delayed");
            if (!hasReset)
                return Tr.tr("%1 left, reset time unavailable").arg(usage.text);
            if (exhausted)
                return Tr.tr("Limit reached, %1 until reset").arg(usage.text);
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
            width: gauge.size - 2 * (gauge.strokeWidth + Tokens.padding.medium)
            height: Math.ceil(usageMetrics.height)
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            fontSizeMode: Text.HorizontalFit
            text: gauge.countingDown ? gauge.resetText() : gauge.quota ? Strings.percentOne(gauge.remainingUsage) : "—"
            font: Tokens.font.title.builders.large.width(90).build()
            color: gauge.exhausted ? Colours.palette.error : gauge.quota ? gauge.accent : Colours.palette.onSurfaceVariant
            Accessible.ignored: true
        }

        StyledText {
            id: countdown

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: usage.bottom
            text: gauge.countingDown ? gauge.resetLabel : gauge.resetText()
            font: Tokens.font.mono.small
            color: Colours.palette.onSurfaceVariant
            Accessible.ignored: true
        }

        StyledRect {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !gauge.exhausted
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.padding.extraSmall
            width: gauge.size * 0.6
            height: Tokens.padding.extraSmall + 1
            radius: height / 2
            color: gauge.bgColour

            StyledRect {
                width: parent.width * gauge.resetFraction
                height: parent.height
                radius: height / 2
                color: gauge.accent
            }
        }
    }
}
