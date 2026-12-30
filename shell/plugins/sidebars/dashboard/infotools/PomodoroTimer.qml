import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

Item {
    id: root

    readonly property string stage: TimerService.pomodoroLongBreak ? I18n.tr("Long break")
        : TimerService.pomodoroBreak ? I18n.tr("Break") : I18n.tr("Focus")
    readonly property bool wide: root.width >= M3Tokens.dp(300)
    readonly property real ringSize: Math.max(M3Tokens.dp(96),
        Math.min(M3Tokens.dp(276), width, height - actions.implicitHeight - dial.spacing))

    Column {
        id: dial
        anchors.centerIn: parent
        spacing: M3Tokens.spacing.large

        ToolCircularProgress {
            id: progress
            anchors.horizontalCenter: parent.horizontalCenter
            implicitSize: root.ringSize
            lineWidth: M3Tokens.dp(10)
            primaryColor: TimerService.pomodoroBreak ? M3Tokens.color.m3tertiary : M3Tokens.color.m3primary
            value: TimerService.pomodoroLapDuration > 0 ? TimerService.pomodoroSecondsLeft / TimerService.pomodoroLapDuration : 0
            Accessible.role: Accessible.ProgressBar
            Accessible.name: root.stage + " · " + remaining.text

            Column {
                anchors.centerIn: parent
                width: progress.width * 0.78
                spacing: M3Tokens.spacing.extraSmall

                M3.Label {
                    width: parent.width
                    visible: progress.height > M3Tokens.dp(148)
                    role: "labelLarge"
                    emphasized: true
                    text: root.stage
                    color: progress.primaryColor
                    horizontalAlignment: Text.AlignHCenter
                }

                M3.Label {
                    id: remaining
                    width: parent.width
                    role: "displayMedium"
                    fontKind: "numeric"
                    emphasized: true
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: M3Tokens.dp(16)
                    horizontalAlignment: Text.AlignHCenter
                    text: {
                        const minutes = Math.floor(TimerService.pomodoroSecondsLeft / 60).toString().padStart(2, "0");
                        const seconds = Math.floor(TimerService.pomodoroSecondsLeft % 60).toString().padStart(2, "0");
                        return `${minutes}:${seconds}`;
                    }
                    color: M3Tokens.color.m3onSurface
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: progress.height > M3Tokens.dp(172)
                    spacing: M3Tokens.spacing.extraSmall
                    Accessible.role: Accessible.StaticText
                    Accessible.name: (TimerService.pomodoroCycle + 1) + " / " + TimerService.cyclesBeforeLongBreak

                    Repeater {
                        model: TimerService.cyclesBeforeLongBreak
                        delegate: Rectangle {
                            required property int index
                            width: M3Tokens.dp(index === TimerService.pomodoroCycle ? 22 : 8)
                            height: M3Tokens.dp(8)
                            radius: height / 2
                            color: index <= TimerService.pomodoroCycle ? progress.primaryColor : progress.trackColor
                        }
                    }
                }
            }
        }

        RowLayout {
            id: actions
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: M3Tokens.spacing.small

            M3.Button {
                size: "s"
                minWidth: M3Tokens.dp(root.wide ? 122 : 92)
                icon: root.wide ? (TimerService.pomodoroRunning ? "pause" : "play_arrow") : ""
                variant: TimerService.pomodoroRunning ? "tonal" : "filled"
                text: TimerService.pomodoroRunning ? I18n.tr("Pause") : TimerService.pomodoroSecondsLeft === TimerService.pomodoroLapDuration ? I18n.tr("Start") : I18n.tr("Resume")
                accessibleName: TimerService.pomodoroRunning ? I18n.tr("Pause Pomodoro") : I18n.tr("Start Pomodoro")
                onClicked: TimerService.togglePomodoro()
            }

            M3.Button {
                size: "s"
                minWidth: M3Tokens.dp(root.wide ? 122 : 92)
                icon: root.wide ? "replay" : ""
                variant: "tonal"
                enabled: TimerService.pomodoroSecondsLeft < TimerService.pomodoroLapDuration || TimerService.pomodoroCycle > 0 || TimerService.pomodoroBreak
                text: I18n.tr("Reset")
                accessibleName: I18n.tr("Reset Pomodoro")
                onClicked: TimerService.resetPomodoro()
            }
        }
    }
}
