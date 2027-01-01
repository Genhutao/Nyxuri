// One normalized displacement for the physical hosting edge. A size or
// orientation change cannot carry a stale X spring onto the new Y axis.
pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui.m3 as M3

QtObject {
    id: root

    required property bool hidden
    required property bool available
    required property string edge
    required property real thickness
    readonly property bool motionAllowed: root.available && M3Motion.travelEnabled
    readonly property bool positive: root.edge === "bottom" || root.edge === "right"
    readonly property real distance: Math.max(0, root.thickness) * (root.positive ? 1 : -1)
    readonly property real offset: root.distance * Math.max(0, Math.min(1, root._position))
    readonly property real alpha: Math.max(0, Math.min(1, root._alpha))
    // A compositor region belongs to the resting surface. Unpublish it
    // before hiding so there is no stationary blur under a moving bar.
    readonly property bool atRest: root.available && !root.hidden && !root.transition.running
        && root._position === 0 && root._alpha === 1
    property bool _ready: false
    property real _position: 0
    property real _alpha: 1

    function sync(animate: bool): void {
        transition.stop();
        const target = root.hidden ? 1 : 0;
        if (!animate || !root.motionAllowed) {
            root._position = target;
            root._alpha = 1 - target;
            return;
        }
        shift.to = target;
        fade.to = 1 - target;
        transition.start();
    }
    Component.onCompleted: {
        sync(false);
        root._ready = true;
    }
    onHiddenChanged: if (root._ready) sync(true)
    onEdgeChanged: if (root._ready) sync(false)
    onMotionAllowedChanged: if (root._ready && !root.motionAllowed) sync(false)

    property ParallelAnimation transition: ParallelAnimation {
        M3.SpatialAnim {
            id: shift
            target: root
            property: "_position"
            speed: M3Motion.fast
            schemeOverride: "standard"
            exiting: root.hidden
        }
        M3.EffectsAnim {
            id: fade
            target: root
            property: "_alpha"
            speed: M3Motion.fast
            duration: M3Motion.scaledDuration(root.hidden ? M3Motion.exitSpatial.duration : M3Motion.effectsSpec(M3Motion.fast).duration)
        }
    }
}
