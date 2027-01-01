import QtQuick
import qs.commons
import qs.ui.m3 as M3

// A single highlight follows the pointer across the actual laid-out member
// slots. No delegate animation or hit target has to chase the mouse.
Item {
    id: root

    required property var members
    required property bool vertical
    required property bool motionAllowed
    required property color ink
    required property bool hovered
    required property bool pressed
    required property point position
    property var _last: null
    readonly property bool follows: root.motionAllowed && M3Motion.travelEnabled
    readonly property real cursor: root.vertical ? root.position.y : root.position.x

    readonly property var bounds: {
        if (!root.visible || !root.enabled || (!root.hovered && !root.pressed))
            return null;
        const cursor = root.cursor;
        let previous = null;
        for (let i = 0; i < root.members.count; ++i) {
            const slot = root.members.itemAt(i);
            if (!slot || !slot.visible || slot.width <= 0 || slot.height <= 0)
                continue;
            const start = root.vertical ? slot.y : slot.x;
            const length = root.vertical ? slot.height : slot.width;
            const cross = Math.min(slot.width, slot.height);
            const next = {start, length, cross};
            if (cursor <= start + length / 2) {
                if (!previous)
                    return next;
                const join = (previous.start + previous.length + start) / 2;
                // Press and hover share the painted pose. The member's own
                // pointer handler still owns the exact, untransformed slot.
                if (!root.follows)
                    return cursor < join ? previous : next;
                const radius = Math.min(previous.length / 2, length / 2, M3Tokens.spacing.medium * M3Motion.travelScale);
                const t = Math.max(0, Math.min(1, 0.5 + (cursor - join) / Math.max(0.01, radius * 2)));
                const mix = t * t * (3 - 2 * t);
                return {
                    start: previous.start + (start - previous.start) * mix,
                    length: previous.length + (length - previous.length) * mix,
                    cross: previous.cross + (cross - previous.cross) * mix
                };
            }
            previous = next;
        }
        return previous;
    }
    // Keep the last local contact during the tint's exit, rather than
    // tilting back toward (0, 0) as the pointer leaves the capsule.
    property real contact: root.bounds
        ? Math.max(-1, Math.min(1, 2 * (root.cursor - root.bounds.start) / root.bounds.length - 1)) : 0
    Behavior on contact {
        enabled: !root.bounds && root.follows && M3Motion.pointerAmount > 0
        M3.EffectsAnim { speed: M3Motion.fast }
    }
    readonly property real inclination: root.follows && root._last
        ? M3Motion.planeAngle(root._last.length, root.contact, 9, M3Motion.pointerAmount) : 0
    onBoundsChanged: if (root.bounds) root._last = root.bounds

    M3.StateLayer {
        id: wash
        readonly property real along: root._last?.length ?? 0
        readonly property real cross: root._last?.cross ?? 0
        readonly property real start: root._last?.start ?? 0
        x: root.vertical ? (parent.width - width) / 2 : start
        y: root.vertical ? start : (parent.height - height) / 2
        width: root.vertical ? cross : along
        height: root.vertical ? along : cross
        radius: Math.min(width, height) / 2
        hovered: root.hovered && !!root.bounds
        pressed: root.pressed && !!root.bounds
        rippleEnabled: root.motionAllowed
        color: root.ink
        transform: Rotation {
            origin.x: wash.width / 2
            origin.y: wash.height / 2
            axis.x: root.vertical ? -1 : 0
            axis.y: root.vertical ? 0 : 1
            axis.z: 0
            angle: root.inclination
        }
        // Redistribute the existing M3 state tint toward the contact.
        // The endpoints are solid in flat mode and never exceed its alpha.
        readonly property real bias: root.inclination / 9
        readonly property Gradient ramp: Gradient {
            orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(root.ink, root.ink.a * (1 - 0.8 * Math.max(0, wash.bias))) }
            GradientStop { position: 1; color: Qt.alpha(root.ink, root.ink.a * (1 + 0.8 * Math.min(0, wash.bias))) }
        }
        lighting: root.inclination ? wash.ramp : null
    }
}
