pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui.m3 as M3

// A stationary viewport owns routing and focus. Its one live child turns
// through the DepthTransition camera. No grab, snapshot or duplicate page.
Item {
    id: root

    default property alias content: face.data
    property bool vertical: false
    property real strength: 1
    property real radius: M3Tokens.shape.extraLarge
    property real position: 0
    property bool motionEnabled: true
    readonly property bool allowed: root.motionEnabled && M3Motion.detailActiveFor(root)
        && root.strength > 0 && M3Motion.spatialAmount > 0 && root.width > 0 && root.height > 0
    readonly property real signedProgress: root.allowed
        ? Math.max(-1, Math.min(1, root.position || root._pulse)) : 0
    readonly property real progress: plate.progress
    readonly property bool raised: plate.lifted
    readonly property real angle: plate.angle
    readonly property bool defocused: root.progress > 0.035 && M3Motion.defocusScale > 0
        && Appearance.transitionBlur && GraphicsInfo.api !== GraphicsInfo.Software
        && GraphicsInfo.api !== GraphicsInfo.Null && width * height < 3400000

    property real _pulse: 0
    property bool _leaving: false
    readonly property real _sign: root.signedProgress < 0 ? -1 : 1
    // A single damped contact at the very end. Both displacement and
    // velocity vanish at the ends. Never shake a stationary page.
    readonly property real _settle: {
        if (_leaving || !landing.running || !M3Motion.shakeScale || progress >= 0.32)
            return 0;
        const u = progress / 0.32;
        return Math.sin(3 * Math.PI * u) * Math.sin(Math.PI * u) * M3Tokens.dp(2)
            * M3Motion.shakeScale * Math.min(1, M3Motion.spatialAmount);
    }

    function reset() {
        rise.stop();
        landing.stop();
        root._pulse = 0;
        root._leaving = false;
    }
    function depart(direction) {
        if (!root.allowed)
            return root.reset();
        landing.stop();
        rise.stop();
        root._leaving = true;
        rise.from = root._pulse;
        rise.to = direction < 0 ? 1 : -1;
        rise.start();
    }
    function arrive(direction) {
        if (!root.allowed || !M3Motion.perspective)
            return root.reset();
        const side = direction < 0 ? -1 : 1;
        const interrupt = !root._leaving && (rise.running || landing.running);
        landing.stop();
        rise.stop();
        root._leaving = false;
        if (interrupt) {
            rise.from = root._pulse;
            rise.to = side;
            rise.start();
        } else {
            root._pulse = side;
            landing.start();
        }
    }
    onAllowedChanged: if (!allowed) root.reset()

    M3.EffectsAnim {
        id: rise
        target: root
        property: "_pulse"
        speed: M3Motion.fast
        onFinished: if (!root._leaving) landing.start()
    }
    M3.EffectsAnim {
        id: landing
        target: root
        property: "_pulse"
        to: 0
        duration: M3Motion.scaledDuration(M3Motion.spatialSpec(M3Motion.fast).duration)
        easing.type: Easing.InOutCubic
        onFinished: root._pulse = 0
    }

    DepthTransition {
        id: plate

        anchors.fill: parent
        open: false
        fullPage: true
        animateOnMount: false
        radius: root.radius
        intensity: root.strength
        driven: Math.abs(root.signedProgress)
        edge: root.vertical ? (root._sign > 0 ? "bottom" : "top") : (root._sign > 0 ? "right" : "left")
        transform: Translate {
            x: root.vertical ? root._settle : root._sign * root.progress * Math.min(M3Tokens.dp(40), root.width * 0.055)
            y: root.vertical ? root._sign * root.progress * Math.min(M3Tokens.dp(34), root.height * 0.045) : root._settle
        }

        Loader {
            anchors.fill: parent
            active: root.raised
            enabled: false
            sourceComponent: Rectangle {
                color: M3Tokens.color.m3surfaceContainer
                radius: M3Tokens.resolvedRadius(root.radius, width, height)
                opacity: Math.min(1, root.progress * 4)
                border.width: M3Tokens.size.divider
                border.color: Qt.alpha(M3Tokens.color.m3primary, 0.35)
                antialiasing: true
            }
        }

        Item {
            id: face
            anchors.fill: parent
            layer.enabled: root.defocused
            layer.effect: TransitionBlur {
                progress: 1 - root.progress * 0.75
                autoPaddingEnabled: false
            }
        }
    }
}
