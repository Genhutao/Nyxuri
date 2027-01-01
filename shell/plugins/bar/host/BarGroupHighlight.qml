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

    readonly property var bounds: {
        if (!root.visible || !root.enabled || (!root.hovered && !root.pressed))
            return null;
        const cursor = root.vertical ? root.position.y : root.position.x;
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
                if (!root.motionAllowed || !M3Motion.travelEnabled || root.pressed)
                    return cursor < join ? previous : next;
                const radius = Math.min(previous.length / 2, length / 2, M3Tokens.spacing.medium * M3Motion.travelScale);
                const t = Math.max(0, Math.min(1, 0.5 + (cursor - join) / (radius * 2)));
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
    onBoundsChanged: if (root.bounds) root._last = root.bounds

    M3.StateLayer {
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
    }
}
