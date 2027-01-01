import QtQuick
import qs.commons
import qs.ui.m3 as M3

// Transient decoration. The contact is already in the fixed card's local
// coordinates. Only entry, release and pressure ease, never pointer travel.
Rectangle {
    id: root

    required property bool managedSurface
    required property bool engaged
    required property bool pressed
    required property bool dragging
    required property point contact

    signal settled()

    property point sample
    property real progress: 0
    property real pressure: root.pressed && !root.dragging && M3Motion.pressScale > 0 ? 1 : 0
    property real carry: root.dragging ? 1 : 0
    readonly property real dx: Math.max(-1, Math.min(1, 2 * root.sample.x / Math.max(1, root.width) - 1))
    readonly property real dy: Math.max(-1, Math.min(1, 2 * root.sample.y / Math.max(1, root.height) - 1))
    readonly property real depth: M3Motion.pointerAmount * root.progress
    readonly property real compression: root.pressure * M3Motion.pressScale
    readonly property real liftScale: root.width > 1.6 * root.height ? 1
        : 1 + root.depth * (0.006 + 0.007 * root.carry - 0.013 * root.compression)

    // A single axis perpendicular to the contact vector avoids stacking
    // X/Y rotations. At the centre the angle vanishes.
    readonly property Rotation tilt: Rotation {
        origin.x: root.width / 2
        origin.y: root.height / 2
        axis.x: -root.dy
        axis.y: root.dx
        axis.z: 0
        angle: M3Motion.planeAngle(Math.max(root.width, root.height),
            root.progress * Math.min(1, Math.hypot(root.dx, root.dy)) * (1 - 0.4 * root.compression - 0.25 * root.carry) / 1.5, 4.2, M3Motion.pointerAmount)
    }

    // Keep the last in-bounds contact on exit, including when Qt clears a
    // pointer point. A re-entry interrupts the same short envelope in place.
    function follow() {
        if (root.engaged)
            root.sample = root.contact;
    }
    function retarget() {
        settle.stop();
        settle.from = root.progress;
        settle.to = root.engaged ? 1 : 0;
        if (settle.from !== settle.to)
            settle.start();
        else if (!root.engaged)
            root.settled();
    }
    onContactChanged: root.follow()
    onEngagedChanged: {
        root.follow();
        root.retarget();
    }
    Component.onCompleted: {
        root.follow();
        if (root.engaged && M3Motion.projecting) {
            settle.stop();
            root.progress = 1;
        } else {
            root.retarget();
        }
    }

    M3.EffectsAnim {
        id: settle

        target: root
        property: "progress"
        speed: M3Motion.fast
        onFinished: {
            if (!root.engaged)
                root.settled();
        }
    }
    Behavior on pressure {
        M3.SpatialAnim { speed: M3Motion.fast }
    }
    Behavior on carry {
        M3.SpatialAnim { speed: M3Motion.fast }
    }

    // A soft ridge follows the pointer over interactive rectangular cards.
    // Its gradient stays inside the existing rounded edge without a layer.
    visible: root.managedSurface
    radius: Appearance.rounding.extraLarge
    opacity: Math.min(1, root.depth * (0.72 + 0.16 * root.carry + 0.12 * root.compression))
    border.width: M3Tokens.size.divider
    border.color: Qt.alpha(M3Tokens.color.m3onSurface, 0.12 + 0.05 * root.dy)
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Qt.alpha(M3Tokens.color.m3surface, 0.04 + 0.04 * root.dx) }
        GradientStop { position: 0.5 + 0.45 * root.dx; color: Qt.alpha(M3Tokens.color.m3onSurface, 0.075) }
        GradientStop { position: 1; color: Qt.alpha(M3Tokens.color.m3surface, 0.04 - 0.04 * root.dx) }
    }
}
