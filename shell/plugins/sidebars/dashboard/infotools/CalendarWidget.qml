pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import "CalendarLayout.js" as CalendarLayout
import "../../../../commons/DateFormat.js" as DateFormat
import qs.commons.i18n

Item {
    id: root

    property bool compact: false
    property bool wheelEnabled: true
    property var selectedDate: null
    readonly property string todayKey: Qt.formatDate(new Date(TimeService.now), "yyyy-MM-dd")
    readonly property date today: new Date(todayKey + "T12:00:00")
    readonly property date viewingDate: selectedDate || today
    readonly property string dateKey: Qt.formatDate(root.viewingDate, "yyyy-MM-dd")
    readonly property var calendarLayout: CalendarLayout.getCalendarLayout(viewingDate, true, root.today)
    readonly property var weekDays: DateFormat.calendarWeekdays(I18nService.language)
    readonly property int rowHeight: root.compact ? M3Tokens.dp(32) : M3Tokens.dp(38)
    readonly property int daySize: root.compact ? M3Tokens.dp(30) : M3Tokens.dp(38)

    function monthTitle(date) {
        return DateFormat.monthTitle(date, I18nService.language, Qt.locale(I18nService.language));
    }

    implicitHeight: calendarColumn.implicitHeight + (root.compact ? M3Tokens.padding.extraSmall * 2 : M3Tokens.padding.small * 2)
    activeFocusOnTab: true
    Accessible.role: Accessible.Table
    Accessible.name: root.dateKey
    Accessible.description: I18n.tr("Use arrow keys to select a date and Ctrl+C to copy")
    Accessible.focusable: true

    function changeMonth(delta) {
        root.selectedDate = CalendarLayout.shiftMonth(root.viewingDate, delta);
    }

    function copyDate() {
        Quickshell.clipboardText = root.dateKey;
        copiedTimer.restart();
    }

    Timer {
        id: copiedTimer
        interval: 1500
    }

    onDateKeyChanged: copiedTimer.stop()

    Keys.onPressed: event => {
        if (event.matches(StandardKey.Copy)) {
            root.copyDate();
        } else if (event.modifiers !== Qt.NoModifier) {
            return;
        } else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) {
            root.changeMonth(event.key === Qt.Key_PageDown ? 1 : -1);
        } else if (event.key === Qt.Key_Home) {
            root.selectedDate = null;
        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
            const step = event.key === Qt.Key_Left ? -1 : event.key === Qt.Key_Right ? 1 : event.key === Qt.Key_Up ? -7 : 7;
            root.selectedDate = CalendarLayout.shiftDay(root.viewingDate, step);
        } else {
            return;
        }
        event.accepted = true;
    }

    WheelHandler {
        enabled: root.wheelEnabled
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            if (event.angleDelta.y)
                root.changeMonth(event.angleDelta.y > 0 ? -1 : 1);
        }
    }

    ColumnLayout {
        id: calendarColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.compact ? M3Tokens.padding.extraSmall : M3Tokens.padding.small
        anchors.leftMargin: root.compact ? M3Tokens.padding.extraSmall : M3Tokens.padding.small
        anchors.rightMargin: root.compact ? M3Tokens.padding.extraSmall : M3Tokens.padding.small
        spacing: root.compact ? M3Tokens.dp(2) : M3Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.dp(4)

            M3.Button {
                size: "xs"
                variant: "text"
                Layout.maximumWidth: Math.max(0, parent.width - M3Tokens.dp(126))
                text: root.monthTitle(root.viewingDate)
                accessibleName: I18n.tr("Jump to current month")
                onClicked: root.selectedDate = null

                PopupToolTip {
                    text: I18n.tr("Jump to current month")
                    extraVisibleCondition: root.dateKey !== root.todayKey && parent.hovered
                }
            }

            Item {
                Layout.fillWidth: true
            }

            M3.IconButton {
                size: "xs"
                variant: "standard"
                icon: copiedTimer.running ? "check" : "content_copy"
                accessibleName: I18n.tr("Copy date") + " · " + root.dateKey
                onClicked: root.copyDate()

                PopupToolTip {
                    text: copiedTimer.running ? I18n.tr("Copied") : parent.accessibleName
                    extraVisibleCondition: parent.hovered
                }
            }

            M3.IconButton {
                size: "xs"
                variant: "standard"
                icon: "chevron_left"
                accessibleName: I18n.tr("Previous month")
                onClicked: root.changeMonth(-1)
            }

            M3.IconButton {
                size: "xs"
                variant: "standard"
                icon: "chevron_right"
                accessibleName: I18n.tr("Next month")
                onClicked: root.changeMonth(1)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 0

            Repeater {
                model: root.weekDays

                delegate: Item {
                    required property string modelData
                    Layout.fillWidth: true
                    implicitHeight: M3Tokens.dp(26)

                    M3.Label {
                        anchors.centerIn: parent
                        role: "labelSmall"
                        emphasized: true
                        text: parent.modelData
                        color: M3Tokens.color.m3onSurfaceVariant
                    }
                }
            }
        }

        Repeater {
            model: 6

            delegate: RowLayout {
                id: weekRow
                required property int index
                readonly property int weekIndex: index
                Layout.fillWidth: true
                spacing: 0

                Repeater {
                    model: 7

                    delegate: Item {
                        required property int index
                        readonly property var cell: root.calendarLayout[weekRow.weekIndex][index]
                        Layout.fillWidth: true
                        implicitHeight: root.rowHeight

                        DayButton {
                            anchors.centerIn: parent
                            date: parent.cell.date
                            day: String(parent.cell.day)
                            todayState: parent.cell.today
                        }
                    }
                }
            }
        }
    }

    component DayButton: M3.Surface {
        id: dayButton
        required property date date
        readonly property bool selected: dayButton.date.getTime() === root.viewingDate.getTime()
        property string day: ""
        property int todayState: 0

        implicitWidth: Math.min(root.daySize, parent?.width ?? 0)
        implicitHeight: implicitWidth
        Accessible.role: Accessible.Cell
        Accessible.name: Qt.formatDate(dayButton.date, "yyyy-MM-dd")
        Accessible.selected: dayButton.selected
        Accessible.onPressAction: root.selectedDate = dayButton.date
        radius: M3Tokens.resolvedRadius(dayButton.todayState === 1 ? M3Tokens.shape.full : M3Tokens.shape.small, width, height)
        animateRadius: false
        surfaceColor: dayButton.todayState === 1 ? M3Tokens.color.m3primary
            : dayButton.selected ? M3Tokens.color.m3secondaryContainer
            : pointer.containsMouse ? Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.hover) : "transparent"

        // One keyboard stop and one focus ring for the full date grid.
        Loader {
            anchors.fill: parent
            active: root.activeFocus && dayButton.selected
            sourceComponent: M3.FocusIndicator {
                active: true
                radius: dayButton.radius
            }
        }

        M3.Label {
            anchors.centerIn: parent
            role: root.compact ? "labelMedium" : "bodyMedium"
            emphasized: dayButton.todayState === 1
            fontKind: "numeric"
            text: dayButton.day
            color: dayButton.todayState === 1
                ? M3Tokens.color.m3onPrimary
                : dayButton.selected ? M3Tokens.color.m3onSecondaryContainer
                : dayButton.todayState === 0 ? M3Tokens.color.m3onSurface : Qt.alpha(M3Tokens.color.m3onSurfaceVariant, 0.72)
        }

        MouseArea {
            id: pointer
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.selectedDate = dayButton.date;
                root.forceActiveFocus(Qt.MouseFocusReason);
            }
        }
    }
}
