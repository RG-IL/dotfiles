pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Components
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.effects
import qs.services

StyledRect {
    id: root

    required property Workspace activeWs
    required property Item mask
    property alias contentColour: colouriser.colorizationColor

    property real start
    property real end

    function runAnim(): void {
        if (!activeWs)
            return;

        const newStart = activeWs.LazyListView.layoutY;
        const goingUp = newStart < start;
        const leadingDuration = Tokens.anim.durations.expressiveDefaultSpatial;
        const trailingDuration = leadingDuration * (Config.bar.workspaces.activeTrail ? 1.5 : 1);

        startAnim.stop();
        endAnim.stop();
        startAnim.to = newStart;
        endAnim.to = newStart + activeWs.LazyListView.preferredHeight;
        startAnim.duration = goingUp ? leadingDuration : trailingDuration;
        endAnim.duration = goingUp ? trailingDuration : leadingDuration;
        startAnim.start();
        endAnim.start();
    }

    onActiveWsChanged: runAnim()
    Component.onCompleted: runAnim()

    clip: true
    y: start + mask.y
    implicitHeight: end - start
    radius: Tokens.rounding.full
    color: Colours.palette.primary

    // Keep the moving highlight beneath the workspace label and app icons.
    gradient: activeWs?.dictating ? dictationGlow : null

    Gradient {
        id: dictationGlow

        GradientStop {
            position: 0
            color: Qt.tint(root.color, Qt.alpha(Colours.palette.primaryContainer, 0.18))
        }

        GradientStop {
            position: 0.5
            color: Colours.palette.inverseSurface

            SequentialAnimation on position {
                running: root.visible && !!root.activeWs?.dictating && Tokens.anim.durations.scale > 0
                loops: Animation.Infinite

                NumberAnimation {
                    from: 0.12
                    to: 0.88
                    duration: 1500
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    from: 0.88
                    to: 0.12
                    duration: 1500
                    easing.type: Easing.InOutSine
                }
            }
        }

        GradientStop {
            position: 1
            color: Qt.tint(root.color, Qt.alpha(Colours.palette.primaryContainer, 0.18))
        }
    }

    Anim on start {
        id: startAnim
    }

    Anim on end {
        id: endAnim
    }

    Connections {
        function onLayoutYChanged(): void {
            root.runAnim();
        }

        function onPreferredHeightChanged(): void {
            root.runAnim();
        }

        target: root.activeWs?.LazyListView ?? null
    }

    Colouriser {
        id: colouriser

        source: root.mask
        sourceColor: Colours.palette.onSurface
        colorizationColor: Colours.palette.onPrimary

        x: 0
        y: -parent.start
        implicitWidth: root.mask.width
        implicitHeight: root.mask.height

        anchors.horizontalCenter: parent.horizontalCenter
    }
}
