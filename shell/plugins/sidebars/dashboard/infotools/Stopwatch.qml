pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

Item {
    id: root

    readonly property bool hasLaps: TimerService.stopwatchLaps.length > 0
    readonly property int elapsedSeconds: Math.floor(TimerService.stopwatchTime / 100)
    readonly property bool wide: root.width >= M3Tokens.dp(300)
    readonly property real ringSize: Math.max(M3Tokens.dp(96),
        Math.min(M3Tokens.dp(276), width, height - controlButtons.implicitHeight - M3Tokens.spacing.large))

    function mainTime(value) {
        const totalSeconds = Math.floor(value) / 100;
        const minutes = Math.floor(totalSeconds / 60).toString().padStart(2, "0");
        const seconds = Math.floor(totalSeconds % 60).toString().padStart(2, "0");
        return `${minutes}:${seconds}`;
    }

    function centiseconds(value) {
        return (Math.floor(value) % 100).toString().padStart(2, "0");
    }

    function formatTime(value) {
        return root.mainTime(value) + "." + root.centiseconds(value);
    }

    function lapText(laps) {
        return laps.map((value, index) => [index + 1, root.formatTime(value),
            root.formatTime(value - (index > 0 ? laps[index - 1] : 0))].join("\t")).join("\n");
    }

    Item {
        anchors.fill: parent

        Item {
            id: elapsedIndicator
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: root.hasLaps ? 0 : controlButtons.anchors.bottomMargin
            height: root.hasLaps ? M3Tokens.dp(56) : root.ringSize

            ToolCircularProgress {
                anchors.centerIn: parent
                visible: !root.hasLaps
                implicitSize: root.ringSize
                lineWidth: M3Tokens.dp(10)
                // Quantize arc changes to one per second, independent of the digits.
                value: visible ? root.elapsedSeconds % 60 / 60 : 0
                enableAnimation: false
            }

            RowLayout {
                anchors.verticalCenter: parent.verticalCenter
                x: root.hasLaps ? 0 : (parent.width - width) / 2
                width: Math.min(implicitWidth, root.hasLaps ? Math.max(0, copyLaps.x - M3Tokens.spacing.small) : root.ringSize * 0.78)
                spacing: 0

                M3.Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.alignment: Qt.AlignBaseline
                    role: root.hasLaps ? "headlineLarge" : "displayMedium"
                    fontKind: "numeric"
                    emphasized: true
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: M3Tokens.dp(14)
                    text: root.mainTime(root.elapsedSeconds * 100)
                    color: M3Tokens.color.m3onSurface
                }

                M3.Label {
                    Layout.alignment: Qt.AlignBaseline
                    role: root.hasLaps ? "titleLarge" : "headlineSmall"
                    fontKind: "numeric"
                    text: "." + root.centiseconds(TimerService.stopwatchTime)
                    color: M3Tokens.color.m3primary
                }
            }

            M3.IconButton {
                id: copyLaps
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                visible: root.hasLaps
                variant: "tonal"
                icon: copiedTimer.running ? "check" : "content_copy"
                accessibleName: copiedTimer.running ? I18n.tr("Copied") : I18n.tr("Copy lap times")
                onClicked: {
                    Quickshell.clipboardText = root.lapText(TimerService.stopwatchLaps);
                    copiedTimer.restart();
                }

                Timer {
                    id: copiedTimer
                    interval: 1500
                }

                PopupToolTip {
                    text: copyLaps.accessibleName
                    extraVisibleCondition: copyLaps.hovered
                }
            }
        }

        StyledListView {
            id: lapsList
            anchors.top: elapsedIndicator.bottom
            anchors.bottom: controlButtons.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: root.hasLaps ? 16 : 0
            anchors.bottomMargin: 16
            spacing: M3Tokens.spacing.extraSmall
            popin: true
            animateMovement: true
            visible: root.hasLaps
            opacity: root.hasLaps ? 1 : 0

            Behavior on opacity {
                M3.EffectsAnim {
                    speed: M3Motion.normal
                }
            }

            model: ScriptModel {
                values: TimerService.stopwatchLaps.map((value, index, values) => values[values.length - 1 - index])
            }

            delegate: Rectangle {
                id: lapItem
                required property int index
                required property var modelData

                readonly property int horizontalPadding: M3Tokens.dp(10)
                readonly property int verticalPadding: M3Tokens.dp(6)
                readonly property int originalIndex: TimerService.stopwatchLaps.length - index - 1
                readonly property real previousLap: originalIndex > 0 ? TimerService.stopwatchLaps[originalIndex - 1] : 0

                width: lapsList.width
                implicitHeight: lapRow.implicitHeight + verticalPadding * 2
                radius: M3Tokens.shape.small
                color: M3Tokens.color.m3surfaceContainerHigh

                RowLayout {
                    id: lapRow
                    anchors.fill: parent
                    anchors.leftMargin: lapItem.horizontalPadding
                    anchors.rightMargin: lapItem.horizontalPadding
                    anchors.topMargin: lapItem.verticalPadding
                    anchors.bottomMargin: lapItem.verticalPadding

                    M3.Label {
                        role: "bodySmall"
                        fontKind: "numeric"
                        text: `${TimerService.stopwatchLaps.length - lapItem.index}.`
                        color: M3Tokens.color.m3onSurfaceVariant
                    }

                    M3.Label {
                        role: "bodySmall"
                        fontKind: "numeric"
                        text: root.formatTime(lapItem.modelData)
                        color: M3Tokens.color.m3onSurface
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    M3.Label {
                        role: "labelSmall"
                        fontKind: "numeric"
                        text: {
                            const delta = lapItem.modelData - lapItem.previousLap;
                            const main = root.mainTime(delta);
                            const shortened = main.startsWith("00:") ? main.slice(3) : main;
                            return `+${shortened}.${root.centiseconds(delta)}`;
                        }
                        color: M3Tokens.color.m3primary
                    }
                }
            }
        }

        RowLayout {
            id: controlButtons
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.hasLaps ? M3Tokens.dp(6) : Math.max(0, (root.height - root.ringSize - height - M3Tokens.spacing.large) / 2)
            spacing: M3Tokens.spacing.small

            M3.Button {
                size: "s"
                minWidth: M3Tokens.dp(root.wide ? 122 : 92)
                icon: root.wide ? (TimerService.stopwatchRunning ? "pause" : "play_arrow") : ""
                variant: TimerService.stopwatchRunning ? "tonal" : "filled"
                text: TimerService.stopwatchRunning ? I18n.tr("Pause") : TimerService.stopwatchTime === 0 ? I18n.tr("Start") : I18n.tr("Resume")
                accessibleName: TimerService.stopwatchRunning ? I18n.tr("Pause stopwatch") : I18n.tr("Start stopwatch")
                onClicked: TimerService.toggleStopwatch()
            }

            M3.Button {
                size: "s"
                minWidth: M3Tokens.dp(root.wide ? 122 : 92)
                variant: "tonal"
                icon: root.wide ? (TimerService.stopwatchRunning ? "flag" : "replay") : ""
                enabled: TimerService.stopwatchTime > 0 || TimerService.stopwatchLaps.length > 0
                text: TimerService.stopwatchRunning ? I18n.tr("Lap") : I18n.tr("Reset")
                accessibleName: TimerService.stopwatchRunning ? I18n.tr("Record lap") : I18n.tr("Reset stopwatch")
                onClicked: {
                    if (TimerService.stopwatchRunning)
                        TimerService.stopwatchRecordLap();
                    else
                        TimerService.stopwatchReset();
                }
            }
        }
    }
}
