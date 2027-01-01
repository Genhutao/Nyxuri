import QtQuick
import qs.commons
import qs.ui.m3 as M3

// Dock and its menu share one hit target. The child icon can travel without
// moving the press target or the anchor used by the popup and drag gesture.
Item {
    id: root

    property string accessibleName: ""
    property bool auxiliaryButtons: false
    property bool dragging: false
    property color buttonColor: "transparent"
    property color accent: M3Tokens.color.m3onSurface
    property color stroke: "transparent"
    property real buttonRadius: M3Tokens.shape.medium
    readonly property bool buttonHovered: root.visible && root.enabled && pointer.containsMouse
    readonly property bool down: pointer.pressed && (pointer.pressedButtons & Qt.LeftButton) !== 0

    signal clicked()
    signal auxiliaryPressed(int button)
    signal pointerDown(var event)
    signal pointerMoved(var event)
    signal pointerUp(var event)
    signal pointerCanceled()

    activeFocusOnTab: enabled
    Accessible.role: Accessible.Button
    Accessible.name: accessibleName
    Accessible.focusable: enabled
    Accessible.onPressAction: if (enabled) clicked()

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            event.accepted = true;
            if (!event.isAutoRepeat && enabled)
                root.clicked();
        }
    }

    M3.Surface {
        anchors.fill: parent
        radius: M3Tokens.resolvedRadius(root.buttonRadius, width, height)
        surfaceColor: root.buttonColor
        border.width: root.stroke.a > 0 ? M3Tokens.size.divider : 0
        border.color: root.stroke
        animateColor: M3Motion.activeFor(root)
        animateRadius: M3Motion.detailActiveFor(root)
        colorAnimSpeed: M3Motion.fast

        M3.StateLayer {
            id: feedback
            anchors.fill: parent
            hovered: root.buttonHovered
            pressed: root.down && !root.dragging
            dragged: root.dragging
            focused: root.activeFocus
            focusInset: true
            color: root.accent
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        z: 10
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: root.auxiliaryButtons ? Qt.LeftButton | Qt.RightButton | Qt.MiddleButton : Qt.LeftButton
        onPressed: event => {
            if (event.button !== Qt.LeftButton) {
                root.auxiliaryPressed(event.button);
                return;
            }
            feedback.startRipple(event.x, event.y);
            root.pointerDown(event);
        }
        onPositionChanged: event => {
            if (root.down)
                root.pointerMoved(event);
        }
        onReleased: event => {
            if (event.button === Qt.LeftButton)
                root.pointerUp(event);
        }
        onClicked: event => {
            if (event.button === Qt.LeftButton)
                root.clicked();
        }
        onCanceled: root.pointerCanceled()
    }
}
