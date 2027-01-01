pragma ComponentBehavior: Bound
import QtQuick
import qs.commons

// Fork & Trim: DesktopCardRelief. The input host stays flat and passes a
// normalized point inside its fixed bounds. Apply transforms to artwork
// only, never to its hit target, viewport or label. Idle delegates keep
// only the Loader, not a rotation, animation, gradient or separate layer.
Loader {
    id: root

    required property bool engaged
    required property point contact // 0..1 along each axis
    property bool permitted: true
    property real radius: 0
    property real maximum: 10
    property bool reflective: true
    readonly property var transforms: root.item ? [root.item.tilt] : []
    readonly property real inclination: root.item?.tilt.angle ?? 0
    readonly property real intensity: root.item?.intensity ?? 0

    property bool _retained: false
    active: (root.engaged || root._retained) && root.permitted && root.width > 0 && root.height > 0
        && M3Motion.detailActiveFor(root) && M3Motion.pointerAmount > 0
    enabled: false
    onLoaded: root._retained = true
    onActiveChanged: if (!active && root._retained) Qt.callLater(root.clearInactive)

    // A press can start a drag in the same event that ends hover. Release
    // the lease after Loader has finished updating its active binding.
    function clearInactive() {
        if (!root.active)
            root._retained = false;
    }

    function release() {
        if (!root.engaged)
            root._retained = false;
    }

    sourceComponent: Rectangle {
        id: plane

        property point sample: Qt.point(0.5, 0.5)
        property real progress: 0
        readonly property real intensity: Math.min(1, plane.progress * M3Motion.pointerAmount)
        readonly property real dx: Math.max(-1, Math.min(1, 2 * plane.sample.x - 1))
        readonly property real dy: Math.max(-1, Math.min(1, 2 * plane.sample.y - 1))
        readonly property real distance: Math.hypot(plane.dx, plane.dy)
        // Project the actual span along the contact vector so wide thumbnails
        // stay bounded even near a corner. A centered pointer has zero tilt.
        readonly property real span: plane.distance > 0
            ? (Math.abs(plane.dx) * width + Math.abs(plane.dy) * height) / plane.distance : width
        readonly property Rotation tilt: Rotation {
            origin.x: plane.width / 2
            origin.y: plane.height / 2
            axis.x: -plane.dy
            axis.y: plane.distance > 0 ? plane.dx : 1
            axis.z: 0
            angle: M3Motion.planeAngle(plane.span, Math.min(1, plane.distance) * plane.progress, root.maximum, M3Motion.pointerAmount)
        }

        // Follow samples directly. Keep the last good point during exit and
        // reverse only the short envelope on re-entry. The shared projection
        // already eases a change of mode, so it needs no second entrance.
        function follow() {
            if (root.engaged && Number.isFinite(root.contact.x) && Number.isFinite(root.contact.y))
                plane.sample = root.contact;
        }
        function engage() {
            plane.follow();
            settle.stop();
            settle.to = root.engaged ? 1 : 0;
            settle.start();
        }
        Component.onCompleted: {
            if (root.engaged && M3Motion.projecting) {
                plane.follow();
                plane.progress = 1;
            } else {
                plane.engage();
            }
        }
        Connections {
            target: root
            function onContactChanged() { plane.follow(); }
            function onEngagedChanged() { plane.engage(); }
        }
        EffectsAnim {
            id: settle
            target: plane
            property: "progress"
            speed: M3Motion.fast
            onFinished: if (!root.engaged) Qt.callLater(root.release)
        }

        visible: root.reflective
        radius: root.radius
        opacity: plane.intensity
        readonly property color highlight: Appearance.m3colors.darkmode ? M3Tokens.color.m3onSurface : M3Tokens.color.m3surfaceBright
        border.width: M3Tokens.size.divider
        border.color: Qt.alpha(plane.highlight, 0.2)
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(plane.highlight, 0) }
            GradientStop { position: 0.5 + 0.45 * plane.dx; color: Qt.alpha(plane.highlight, 0.12) }
            GradientStop { position: 1; color: Qt.alpha(plane.highlight, 0) }
        }
    }
}
