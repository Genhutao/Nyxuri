pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

// The narrow strip lives just outside the inside edge of the sheet. It never
// grabs a slider, a scrolling list, a notification or a control inside it.
Item {
    id: root

    required property Item sheet
    required property bool onLeft
    required property bool presented
    required property bool operational
    required property real exposure
    readonly property real direction: root.onLeft ? -1 : 1
    readonly property real offset: root.distance * root.direction
    readonly property real threshold: Math.min(M3Tokens.dp(112), root.sheet.width * 0.32)
    readonly property real fraction: Math.min(1, Math.max(0, root.distance / Math.max(1, root.sheet.width)))
    readonly property real strength: 1 - root.fraction * root.fraction
    readonly property bool tracking: input.pressed
    property real distance: 0
    property bool dismissing: false
    signal dismissRequested()

    visible: root.presented && root.sheet.visible && root.sheet.height > 0 && root.exposure > 0
    enabled: root.operational
    width: M3Tokens.dp(24)
    height: Math.min(root.sheet.height, M3Tokens.dp(120))
    x: root.onLeft ? root.sheet.x + root.sheet.width : root.sheet.x - width
    y: root.sheet.y + (root.sheet.height - height) / 2
    opacity: Math.min(1, Math.max(0, root.exposure)) * root.strength

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: I18n.tr("Drag to the edge to close")
    Accessible.onPressAction: root.dismissRequested()
    Keys.onSpacePressed: root.dismissRequested()
    Keys.onEnterPressed: root.dismissRequested()
    Keys.onReturnPressed: root.dismissRequested()

    function reset() {
        settle.stop();
        root.dismissing = false;
        root.distance = 0;
    }

    function glide(to, closing) {
        settle.stop();
        root.dismissing = closing;
        if (!M3Motion.travelEnabled || !M3Motion.activeFor(root)) {
            if (!closing)
                root.distance = 0;
            return;
        }
        settle.from = root.distance;
        settle.to = to;
        settle.start();
    }

    function release(canceled) {
        if (root.dismissing)
            return;
        const close = !canceled && root.operational && root.threshold > 0 && root.distance >= root.threshold;
        root.glide(close ? root.sheet.width : 0, close);
        if (close)
            root.dismissRequested();
    }

    onOperationalChanged: {
        if (root.operational && (root.dismissing || root.distance !== 0))
            root.glide(0, false);
        else if (!root.operational && !root.dismissing && root.distance !== 0)
            root.glide(root.sheet.width, true);
    }
    onPresentedChanged: if (!root.presented) root.reset()
    onOnLeftChanged: root.reset()

    M3.SpatialAnim {
        id: settle

        target: root
        property: "distance"
        speed: M3Motion.fast
        exiting: root.dismissing
    }

    Connections {
        target: M3Motion
        function onTravelEnabledChanged() {
            if (!M3Motion.travelEnabled && settle.running) {
                settle.stop();
                if (!root.dismissing)
                    root.distance = 0;
            }
        }
    }

    MouseArea {
        id: input

        property real pointerStart: 0
        property real startDistance: 0
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        hoverEnabled: true
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

        onPressed: mouse => {
            settle.stop();
            root.dismissing = false;
            // Recover the pointer's uncompressed position. Grabbing the
            // rebound on the far side of zero must not snap it to rest.
            const slack = M3Tokens.dp(14);
            startDistance = root.distance >= 0 ? root.distance
                : slack * root.distance / Math.max(0.01, slack + root.distance);
            pointerStart = input.mapToItem(root.parent, mouse.x, mouse.y).x;
        }
        onPositionChanged: mouse => {
            if (!pressed || !root.operational)
                return;
            // Measure in the stationary host, never against the moving grip.
            const pointer = input.mapToItem(root.parent, mouse.x, mouse.y).x;
            const delta = startDistance + (pointer - pointerStart) * root.direction;
            // Resist pulling past the resting position, then follow one-to-one.
            const slack = M3Tokens.dp(14);
            root.distance = delta >= 0 ? Math.min(delta, root.sheet.width)
                : -slack * (-delta / (slack - delta));
        }
        onReleased: root.release(false)
        onCanceled: root.release(true)
    }

    Rectangle {
        id: handle

        readonly property bool hot: input.containsMouse || input.pressed || root.activeFocus
        readonly property bool armed: root.distance >= root.threshold && root.threshold > 0
        anchors.centerIn: parent
        width: hot ? M3Tokens.dp(5) : M3Tokens.dp(3)
        height: Math.min(root.height, M3Tokens.dp(armed ? 64 : hot ? 52 : 38))
        radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
        color: armed ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurface
        opacity: hot ? 1 : 0.38
        border.color: Qt.alpha(M3Tokens.color.m3surface, 0.38)
        border.width: M3Tokens.size.divider
        antialiasing: true

        Behavior on height {
            enabled: M3Motion.travelEnabled && M3Motion.detailActiveFor(root)
            M3.SpatialAnim { speed: M3Motion.fast }
        }
        Behavior on opacity {
            enabled: M3Motion.detailActiveFor(root)
            M3.EffectsAnim { speed: M3Motion.fast }
        }

        M3.FocusIndicator {
            radius: handle.radius
            active: root.activeFocus
        }
    }
}
