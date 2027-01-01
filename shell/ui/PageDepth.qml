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

    // A single clock carries both live faces through the turn. Start with
    // the old page in place. Hand off its input before the crest. Keep the
    // outgoing face only for the short overlap, never for the landing.
    readonly property real mix: _blending ? _smooth((_phase - 0.22) / 0.38) : 1
    readonly property bool forward: root._target > 0
    readonly property bool busy: track.running || !!_pending || !!_queued
    readonly property bool canTurn: allowed && M3Motion.perspective
    property real _pulse: 0
    property real _phase: 1
    property real _startPose: 0
    property real _target: 1
    property bool _leaving: false
    property bool _preparing: false
    property bool _blending: false
    property var _pending: null
    property var _queued: null
    property real _queuedSide: 1
    readonly property real _sign: root.signedProgress < 0 ? -1 : 1
    readonly property real _settle: {
        if (_leaving || !track.running || !M3Motion.shakeScale || _phase < 0.68)
            return 0;
        const u = (_phase - 0.68) / 0.32;
        return Math.sin(3 * Math.PI * u) * Math.sin(Math.PI * u) * M3Tokens.dp(1.5)
            * M3Motion.shakeScale * Math.min(1, M3Motion.spatialAmount * root.strength);
    }

    function _smooth(value) {
        const t = Math.max(0, Math.min(1, value));
        return t * t * (3 - 2 * t);
    }

    function reset() {
        const commit = root._queued || root._pending;
        root._pending = null;
        root._queued = null;
        track.stop();
        root._blending = false;
        root._leaving = false;
        root._preparing = false;
        root._startPose = 0;
        root._phase = 1;
        root._pulse = 0;
        if (commit)
            commit();
    }

    function _start(side, leaving, callback) {
        track.stop();
        root._queued = null;
        root._pending = callback;
        root._blending = false;
        root._startPose = root._pulse;
        root._target = side;
        root._leaving = leaving;
        root._preparing = false;
        root._phase = 0;
        track.start();
    }

    // A second request before the handoff replaces the destination. During
    // overlap, coalesce until the retiring face has gone. At most two live
    // pages can be visible, even on a held navigation key.
    function exchange(direction, callback) {
        if (!root.canTurn) {
            root._queued = callback;
            return root.reset();
        }
        const side = direction < 0 ? -1 : 1;
        if (root.mix < 1) {
            root._queuedSide = side;
            root._queued = callback;
        } else if (root._pending && root._target === side) {
            root._pending = callback;
        } else {
            root._start(side, false, callback);
        }
    }

    function _advance() {
        if (root._queued && root.mix === 1)
            root._start(root._queuedSide, false, root._queued);
    }

    // Give asynchronous pages immediate feedback without fading to empty.
    // Hold a shallow pose if loading outlasts the lead-in. No idle timer.
    function prepare(direction) {
        if (!root.canTurn || root.mix < 1)
            return;
        root._start(direction < 0 ? -0.18 : 0.18, true, null);
        root._preparing = true;
    }

    // Returning to the displayed route before the handoff unwinds only the
    // distance already travelled. Never take a second full turn to nowhere.
    function settle() {
        root._queued = null;
        if (!root._pending && !root._preparing)
            return;
        root._pending = null;
        if (!root.canTurn || !root._pulse)
            root.reset();
        else
            root._start(0, true, null);
    }

    function depart(direction) {
        if (!root.canTurn)
            return root.reset();
        root._start(direction < 0 ? 1 : -1, true, null);
    }

    function arrive(direction) {
        if (!root.canTurn)
            return root.reset();
        root._start(direction < 0 ? -1 : 1, false, null);
    }

    onAllowedChanged: if (!allowed) root.reset()
    on_PhaseChanged: {
        const crest = root._leaving ? 1 : 0.4;
        const t = root._phase;
        root._pulse = M3Motion.turnPose(t, root._startPose, root._target, crest);
        if (root._pending && t >= 0.22) {
            const commit = root._pending;
            root._pending = null;
            root._blending = true;
            commit();
        }
        if (t >= 0.60 && root._queued)
            Qt.callLater(root._advance);
    }

    M3.EffectsAnim {
        id: track
        target: root
        property: "_phase"
        from: 0
        to: 1
        duration: M3Motion.scaledDuration(root._leaving
            ? M3Motion.effectsSpec(M3Motion.fast).duration
            : M3Motion.spatialSpec(M3Motion.normal).duration)
        easing.bezierCurve: M3Motion.linearClock
        onFinished: {
            root._blending = false;
            if (!root._leaving)
                root._pulse = 0;
            root._advance();
        }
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
