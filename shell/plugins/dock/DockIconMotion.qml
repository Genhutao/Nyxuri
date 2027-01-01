import QtQuick
import qs.commons
import qs.ui.m3 as M3

// Magnification follows the screen edge, never the pointer coordinate.
// Clip the gain so a 64 px icon and its neighbor fit two adjacent slots.
Item {
    id: root

    required property string edge
    required property bool floating
    required property bool hovered
    required property bool pressed
    required property bool dragging
    required property real proximity
    required property real slotPitch
    property real lensOffset: 0
    property real pageTurn: 0
    readonly property bool moving: M3Motion.detailActiveFor(root)
    readonly property bool vertical: root.edge === "left" || root.edge === "right"
    readonly property real peakGain: {
        if (!root.moving || !root.floating || root.width <= 0)
            return 0;
        // Two neighbors peak together at 0.844 each on the smoothstep.
        const room = Math.max(0, (root.slotPitch / root.width - 1) * 1.1);
        return Math.min(0.32 * M3Motion.travelScale, room);
    }
    readonly property real gain: root.proximity * root.peakGain
    // The pointer-facing neighbors rotate in opposite directions. At the
    // pointer and beyond two slots the same profile is exactly flat. Only
    // nearby artwork subscribes to the live 2D/3D transition.
    readonly property real lensAngle: {
        if (!root.moving || !root.floating || root.proximity <= 0 || !root.lensOffset)
            return 0;
        const turn = Math.max(-1, Math.min(1, 1.8 * root.lensOffset * root.proximity));
        return M3Motion.planeAngle(root.width, turn, 12, M3Motion.pointerAmount);
    }
    // Open a small gap toward the picked slot. Only the artwork fans out,
    // never the list's press targets, tooltip anchors or drag coordinates.
    readonly property real inclination: root.pageTurn && root.moving
        ? M3Motion.planeAngle(root.width, root.pageTurn, 12) + (1 - Math.abs(root.pageTurn)) * root.lensAngle
        : root.lensAngle
    readonly property real spread: root.pageTurn * M3Motion.travelScale * M3Tokens.spacing.small
        - (1 - Math.abs(root.pageTurn)) * root.lensAngle / 12 * Math.min(M3Tokens.spacing.extraSmall, root.width * 0.04)
    readonly property real lift: {
        if (!root.moving || (root.pressed && !root.dragging))
            return 0;
        if (root.dragging)
            return M3Motion.travelScale * M3Tokens.spacing.extraSmall;
        return !root.floating && root.hovered ? M3Motion.travelScale * M3Tokens.dp(2) : 0;
    }

    property real _gain: !root.moving ? 0 : root.dragging ? 0.06 * M3Motion.travelScale
        : root.pressed ? -0.09 * M3Motion.pressScale : 0
    property real _rise: root.lift
    scale: root.moving ? 1 + root.gain + root._gain : 1
    transformOrigin: root.edge === "left" ? Item.Left : root.edge === "right" ? Item.Right
        : root.edge === "top" ? Item.Top : Item.Bottom
    transform: [
        Rotation {
            origin.x: root.width / 2
            origin.y: root.height / 2
            axis.x: root.vertical ? -1 : 0
            axis.y: root.vertical ? 0 : 1
            axis.z: 0
            angle: root.inclination
        },
        Translate {
            x: !root.moving ? 0 : root.edge === "left" ? root._rise : root.edge === "right" ? -root._rise : root.spread
            y: !root.moving ? 0 : root.edge === "top" ? root._rise : root.edge === "bottom" ? -root._rise : root.spread
        }
    ]

    Behavior on _gain {
        enabled: root.moving
        M3.SpatialAnim { speed: M3Motion.fast }
    }
    Behavior on _rise {
        enabled: root.moving
        M3.SpatialAnim { speed: M3Motion.fast }
    }
}
