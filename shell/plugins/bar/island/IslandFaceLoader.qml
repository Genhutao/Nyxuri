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
    property real _offset: 0
    readonly property bool animated: root.motionAllowed && M3Motion.detailActiveFor(root)
    readonly property bool moving: root.animated && M3Motion.travelEnabled
    readonly property real shift: root.moving ? root._offset : 0

    opacity: root.animated ? root._presence : 1
    enabled: root.opacity > 0.1
    transform: Translate {
        x: root.vertical ? 0 : root.shift
        y: root.vertical ? root.shift : 0
    }

    Component.onCompleted: root._mounted = true
    onVerticalChanged: settle()
    onAnimatedChanged: if (!root.animated) settle()
    onMovingChanged: {
        if (!root.moving) {
            slide.stop();
            root._offset = 0;
        }
    }
    onFaceKeyChanged: {
        if (!root._mounted || !root.animated || root.retiring)
            return;
        retreat.stop();
        arrive.restart();
        if (root.moving)
            slide.restart();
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
            root._presence = 1;
        }
    }

    function settle(): void {
        arrive.stop();
        slide.stop();
        retreat.stop();
        root._presence = 1;
        root._offset = 0;
    }

    M3.EffectsAnim {
        id: arrive
        target: root
        property: "_presence"
        speed: M3Motion.fast
        from: 0.56
        to: 1
    }
    M3.SpatialAnim {
        id: slide
        target: root
        property: "_offset"
        speed: M3Motion.fast
        schemeOverride: "standard"
        // Start inside the pill. In particular, an edge-to-edge material
        // avatar must never slide through the capsule's rounded leading end.
        from: Math.min(M3Tokens.spacing.extraSmall * M3Motion.travelScale, M3Tokens.spacingRaw.extraSmall)
        to: 0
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
