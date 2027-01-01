pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.services
import qs.ui
import qs.ui.m3 as M3
import "../../commons/DateFormat.js" as DateFormat

// One shared minute tick drives the dial, sculpture and date. Marks and text
// stay in screen space so the preview remains legible in either view.
M3.Surface {
    id: root

    readonly property double minuteEpoch: Math.floor(TimeService.now / 60000)
    readonly property date currentTime: new Date(root.minuteEpoch * 60000)
    readonly property int minutes: root.currentTime.getMinutes()
    readonly property string formattedTime: UiPreferences.shortTime(root.currentTime)
    readonly property string dateText: DateFormat.compactDate(root.currentTime, I18nService.language,
        Qt.locale(I18nService.language), "ddd · d MMM")
    readonly property string accessibleText: root.formattedTime + ", " + root.dateText
    readonly property real inset: Math.min(M3Tokens.padding.large, root.width / 10, root.height / 10)
    readonly property real textWidth: Math.max(0, root.width - 2 * root.inset)

    tonalElevation: 2
    radius: Math.min(M3Tokens.shape.extraExtraLarge, width / 4, height / 4)
    border.color: M3Tokens.surfaceBorder("transparent")
    border.width: M3Tokens.surfaceBorders ? M3Tokens.size.divider : 0
    animateRadius: false
    animateColor: false
    Accessible.name: root.accessibleText
    Accessible.role: Accessible.Clock

    Item {
        id: dial

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: root.inset
        width: Math.max(0, Math.min(root.textWidth, timeRow.y - root.inset - M3Tokens.spacing.small))
        height: width

        Repeater {
            model: UiPreferences.sidebarSpatialMarks ? 12 : 0
            delegate: Item {
                id: mark

                required property int index
                readonly property bool cardinal: index % 3 === 0

                anchors.fill: parent
                rotation: index * 30

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: M3Tokens.dp(mark.cardinal ? 3 : 2)
                    height: M3Tokens.dp(mark.cardinal ? 10 : 5)
                    radius: width / 2
                    color: mark.cardinal ? M3Tokens.color.m3secondary : M3Tokens.color.m3outlineVariant
                    antialiasing: true
                }
            }
        }

        Item {
            visible: UiPreferences.sidebarSpatialMarks
            anchors.fill: parent
            rotation: root.minutes * 6

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: M3Tokens.dp(10)
                height: width
                radius: width / 2
                color: M3Tokens.color.m3primary
                antialiasing: true
            }
        }

        SpatialCanvas {
            anchors.fill: parent
            anchors.margins: UiPreferences.sidebarSpatialMarks ? M3Tokens.padding.small : 0
            objectFocus: 1
            transparent: true
            kind: UiPreferences.sidebarSpatialShape === "blossom" ? 1
                : UiPreferences.sidebarSpatialShape === "ribbon" ? 2 : 0
            // Sample the pose once a minute. No continuous rotation or animation timer.
            spin: exposed && M3Motion.detailActiveFor(root)
                ? Math.sin(root.minutes * Math.PI / 30) * 18 * M3Motion.spatialAmount : 0
        }
    }

    Item {
        id: timeRow

        readonly property real suffixWidth: period.visible ? period.implicitWidth + M3Tokens.spacing.small : 0

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: calendarDate.top
        width: root.textWidth
        height: Math.min(root.height / 4, M3Tokens.scaledSize(M3Tokens.type.emphasized.displayLarge.lineHeight))

        M3.Label {
            id: digits

            width: Math.max(0, parent.width - timeRow.suffixWidth)
            height: parent.height
            text: root.formattedTime.split(" ")[0]
            role: "displayLarge"
            emphasized: true
            fontKind: "numeric"
            font.features: ({ "tnum": 1 })
            fontSizeMode: Text.Fit
            minimumPixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.size)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: M3Tokens.color.m3onSurface
        }

        M3.Label {
            id: period

            visible: UiPreferences.useTwelveHourClock
            x: (digits.width + digits.contentWidth) / 2 + M3Tokens.spacing.small
            anchors.baseline: digits.baseline
            text: root.formattedTime.split(" ").slice(1).join(" ")
            role: "labelLarge"
            emphasized: true
            color: M3Tokens.color.m3primary
        }
    }

    M3.Label {
        id: calendarDate

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.inset
        width: root.textWidth
        height: Math.min(root.height / 8, M3Tokens.scaledSize(M3Tokens.type.baseline.titleMedium.lineHeight))
        text: root.dateText
        role: "titleMedium"
        fontSizeMode: Text.Fit
        minimumPixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: M3Tokens.color.m3onSurfaceVariant
    }
}
