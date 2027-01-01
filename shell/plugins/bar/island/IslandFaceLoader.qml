import QtQuick
import qs.commons
import qs.ui.m3 as M3

// Keep one live face. Holding an outgoing loader would also hold its service
// leases, popup handlers and layout measurements. A level update within one
// OSD channel can interrupt a dismissal without replaying the whole entrance.
Loader {
    id: root

    required property bool motionAllowed
    required property bool vertical
    required property string faceKey
    required property bool retiring
    required property int retreatDuration

    property bool _mounted: false
    property real _presence: 1
    property real _phase: 1
    property real _start: 0
    property real _side: 1
    property string _previous: ""
    readonly property bool animated: root.motionAllowed && M3Motion.detailActiveFor(root)
    readonly property bool moving: root.animated && M3Motion.travelEnabled
    readonly property real shift: root.moving && root._phase < 1
        ? M3Motion.turnPose(root._phase, root._start, root._side) : 0

    // A single live face and a stationary hit target. The transient turn
    // belongs to the artwork, including when the provider changes mid-turn.
    opacity: root.animated ? root._presence * (1 - 0.14 * Math.abs(root.shift)) : 1
    enabled: root.opacity > 0.1

    Component.onCompleted: {
        root._previous = root.faceKey;
        root._mounted = true;
    }
    onVerticalChanged: settle()
    onAnimatedChanged: if (!root.animated) settle()
    onMovingChanged: {
        if (!root.moving) {
            slide.stop();
            root._phase = 1;
        }
    }
    onFaceKeyChanged: {
        const last = root._previous;
        root._previous = root.faceKey;
        if (!root._mounted || !root.animated || root.retiring)
            return;
        retreat.stop();
        if (root._presence < 1)
            arrive.restart();
        if (root.moving) {
            const channels = ["osd/volume", "osd/brightness", "osd/keyboard"];
            const start = root.shift;
            slide.stop();
            root._start = start;
            root._side = channels.indexOf(root.faceKey) < channels.indexOf(last) ? -1 : 1;
            slide.restart();
        }
    }
    onRetiringChanged: {
        if (!root._mounted || !root.animated)
            return;
        if (root.retiring) {
            arrive.stop();
            retreat.restart();
        } else if (!arrive.running && (retreat.running || root._presence < 1)) {
            // An auto-repeat keystroke during the last frames of dismissal.
            retreat.stop();
            arrive.start();
        }
    }

    function settle(): void {
        arrive.stop();
        slide.stop();
        retreat.stop();
        root._presence = 1;
        root._phase = 1;
    }

    M3.EffectsAnim {
        id: arrive
        target: root
        property: "_presence"
        speed: M3Motion.fast
        to: 1
    }
    M3.EffectsAnim {
        id: slide
        target: root
        property: "_phase"
        duration: M3Motion.scaledDuration(M3Motion.effectsSpec(M3Motion.normal).duration)
        easing.bezierCurve: M3Motion.linearClock
        from: 0
        to: 1
    }
    M3.EffectsAnim {
        id: retreat
        target: root
        property: "_presence"
        duration: root.retreatDuration
        easing.bezierCurve: M3Motion.exitSpatial.bezierCurve
        to: 0
    }
}
