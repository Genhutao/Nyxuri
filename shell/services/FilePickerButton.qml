pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui.m3 as M3

// A bounded focus ring keeps keyboard feedback visible inside both scrollers.
// TapHandler yields to a drag, so scrolling never activates a tile or place.
M3.ButtonSurface {
    id: root

    required property string label
    property bool chosen: false
    readonly property color ink: root.chosen ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
    signal clicked
    signal doubleClicked

    surfaceColor: root.chosen ? M3Tokens.color.m3secondaryContainer : "transparent"
    stateLayerColor: root.ink
    hovered: hover.hovered
    focused: root.activeFocus
    pressed: tap.pressed || root.keyHeld
    showFocusRing: false
    activeFocusOnTab: root.enabled
    Accessible.role: Accessible.Button
    Accessible.name: root.label
    Accessible.focusable: root.enabled
    Accessible.onPressAction: if (root.enabled) root.clicked()

    Keys.onPressed: event => {
        if (root.pressKey(event))
            root.clicked();
    }
    Keys.onReleased: event => root.releaseKey(event)

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        id: tap
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.DragThreshold
        onPressedChanged: {
            if (pressed) {
                if (root.activeFocusOnTab)
                    root.forceActiveFocus(Qt.MouseFocusReason);
                root.startRipple(point.position.x, point.position.y);
            } else {
                root.finishRipple();
            }
        }
        onCanceled: root.clearRipple()
        onTapped: root.clicked()
        onDoubleTapped: root.doubleClicked()
    }

    M3.FocusIndicator {
        active: root.enabled && root.focused
        inset: true
        radius: root.radius
    }
}
