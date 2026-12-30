import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Notifications
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import "InboxNavigation.js" as Inbox

M3.Surface {
    id: root

    property string iconName: ""
    property string buttonText: ""
    property string accessibleName: buttonText
    property Flickable scrollHost: null
    property string urgency: NotificationUrgency.Normal.toString()
    readonly property bool critical: urgency === NotificationUrgency.Critical || urgency === NotificationUrgency.Critical.toString()
    readonly property bool iconOnly: iconName !== "" && buttonText === ""
    readonly property color fgColor: root.critical ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface

    signal clicked

    implicitHeight: M3Tokens.dp(34)
    implicitWidth: iconOnly ? M3Tokens.dp(40) : Math.max(M3Tokens.dp(64), contentRow.implicitWidth + M3Tokens.padding.large * 2)
    radius: M3Tokens.shape.small
    animateRadius: false
    surfaceColor: root.critical ? M3Tokens.color.m3secondaryContainer : M3Tokens.color.m3surfaceContainerHighest
    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName
    Accessible.focusable: root.activeFocusOnTab
    Accessible.onPressAction: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()
    onActiveFocusChanged: {
        if (root.activeFocus && root.scrollHost) {
            const host = root.scrollHost;
            host.contentX = Inbox.revealOffset(host.originX, host.contentX, host.width, host.contentWidth, root.x, root.width);
        }
    }

    M3.StateLayer {
        id: stateLayer
        anchors.fill: parent
        radius: root.radius
        hovered: pointer.containsMouse
        focused: root.activeFocus
        focusInset: true
        pressed: pointer.pressed
        color: root.fgColor
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: M3Tokens.dp(6)

        MaterialSymbol {
            visible: root.iconName !== ""
            text: root.iconName
            iconSize: M3Tokens.size.iconS
            color: root.fgColor
        }

        M3.Label {
            visible: root.buttonText !== ""
            role: "bodySmall"
            emphasized: true
            text: root.buttonText
            color: root.fgColor
            maximumLineCount: 1
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
        onReleased: stateLayer.finishRipple()
        onCanceled: stateLayer.clearRipple()
        onClicked: root.clicked()
    }
}
