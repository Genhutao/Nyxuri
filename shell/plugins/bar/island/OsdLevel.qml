import QtQuick
import qs.commons
import qs.ui.m3 as M3

// Read-only meter. The caret and the number move on the same hardware
// event. Only the ink follows; it can never delay or quantize the readout.
Item {
    id: root

    required property real level
    required property color accent
    required property bool motionAllowed
    readonly property real value: Number.isFinite(root.level) ? Math.max(0, Math.min(1, root.level)) : 0
    readonly property bool tracking: root.motionAllowed && M3Motion.travelEnabled && M3Motion.activeFor(root)
    readonly property real stroke: Math.min(height, M3Tokens.spacing.extraSmall)
    readonly property real dot: Math.max(M3Tokens.size.divider, Math.round(root.stroke / 2))
    readonly property int divisions: width >= M3Tokens.size.controlXS ? 4 : 2
    property real ink: 0
    property bool _mounted: false

    implicitHeight: M3Tokens.spacing.small
    implicitWidth: M3Tokens.size.controlS
    Component.onCompleted: {
        root.ink = root.value;
        root._mounted = true;
    }
    onTrackingChanged: if (root._mounted && !root.tracking) settle()
    onValueChanged: {
        if (!root._mounted)
            return;
        if (root.tracking) {
            // The change handler can run before a binding on Animation.to
            // re-evaluates. Capture this sample before starting the tween.
            follow.stop();
            follow.to = root.value;
            follow.start();
        } else {
            settle();
        }
    }

    function settle(): void {
        follow.stop();
        root.ink = root.value;
    }

    M3.EffectsAnim {
        id: follow
        target: root
        property: "ink"
        speed: M3Motion.fast
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: root.stroke
        radius: height / 2
        color: Qt.alpha(root.accent, 0.2)
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, parent.width * root.ink)
        height: root.stroke
        radius: height / 2
        color: root.accent
    }

    Repeater {
        model: root.divisions - 1
        delegate: Rectangle {
            required property int index
            readonly property real point: (index + 1) / root.divisions
            x: Math.round(parent.width * point - width / 2)
            anchors.verticalCenter: parent.verticalCenter
            width: root.dot
            height: width
            radius: width / 2
            color: point <= root.ink ? M3Tokens.color.m3onPrimary : Qt.alpha(root.accent, 0.8)
        }
    }

    Rectangle {
        x: Math.round(Math.max(0, parent.width - width) * root.value)
        anchors.verticalCenter: parent.verticalCenter
        width: root.dot
        height: parent.height
        radius: width / 2
        color: root.accent
    }
}
