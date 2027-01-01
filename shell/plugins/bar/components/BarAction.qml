// Fork & Trim: M3.IconButton and the bar's original RippleButton pointer protocol.
// Compact bar targets share M3 feedback without extending into adjacent slots.
pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui.m3 as M3
import "../common"

M3.ButtonSurface {
    id: root

    property string accessibleName: ""
    property int buttons: Qt.LeftButton
    property bool activateOnPress: false
    property real restingRadius: M3Tokens.shape.full
    property real horizontalPadding: M3Tokens.spacing.medium
    readonly property bool presented: BarMotion.presented(root)
    readonly property bool motionAllowed: root.presented && M3Motion.detailActiveFor(root)
    readonly property real iconScale: root.motionAllowed ? root.symbolScale : 1

    signal clicked()
    signal rightPressed()
    signal middlePressed()

    enabled: true
    // Qt skips disabled/hidden items automatically. Do not revoke the
    // active item's tab flag while a submenu is replacing it.
    activeFocusOnTab: true
    surfaceColor: "transparent"
    stateLayerColor: M3Tokens.color.m3primary
    animateColor: root.motionAllowed
    animateRadius: root.motionAllowed && M3Motion.pressScale > 0
    colorAnimSpeed: M3Motion.fast
    radius: {
        const resting = M3Tokens.resolvedRadius(root.restingRadius, root.width, root.height);
        return root.animateRadius && root.pressed
            ? resting - Math.min(resting * 0.4, M3Tokens.spacing.extraSmall * M3Motion.pressScale)
            : resting;
    }
    hovered: root.enabled && root.presented && pointer.containsMouse
    contactArea: pointer
    pressed: root.enabled && root.presented && (pointer.containsPress || root.keyHeld)
    focused: root.activeFocus && root.presented
    rippleEnabled: root.motionAllowed
    opacity: root.enabled ? 1 : M3Tokens.stateOpacity.disabledContent

    Accessible.name: root.accessibleName
    Accessible.role: Accessible.Button
    Accessible.focusable: root.enabled && root.presented && root.activeFocusOnTab
    Accessible.onPressAction: if (root.enabled && root.presented) root.clicked()

    Keys.onPressed: event => {
        if (root.presented && root.pressKey(event))
            root.clicked();
    }
    Keys.onReleased: event => root.releaseKey(event)

    MouseArea {
        id: pointer
        anchors.fill: parent
        enabled: root.enabled && root.presented
        acceptedButtons: root.buttons
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: event => {
            root.startRipple(event.x, event.y);
            if (event.button === Qt.RightButton)
                root.rightPressed();
            else if (event.button === Qt.MiddleButton)
                root.middlePressed();
            else if (root.activateOnPress)
                root.clicked();
        }
        onClicked: event => {
            if (event.button === Qt.LeftButton && !root.activateOnPress)
                root.clicked();
        }
        onReleased: root.finishRipple()
        onCanceled: root.clearRipple()
    }
}
