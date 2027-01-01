pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui.m3 as M3

// Forked from the launcher's AppIconFold. Instead of a square hinge, project
// a rounded plate through a finite lens. The live face always has the same
// parent and layout. Its transform, the small rim and the light all retire
// on landing. There is no offscreen copy of the face.
Item {
    id: root

    default property alias content: front.data

    required property bool open
    property real radius: M3Tokens.shape.extraLarge
    property string edge: "top"
    property real intensity: 1
    property real pull: 0
    // Navigation can supply the signed page track directly. The host owns
    // its timing, so the last frame must not start another release spring.
    property real driven: 0
    property bool fullPage: false
    property bool animateOnMount: true
    // Mesh children project themselves from progress. In that case keep
    // the one-shot gesture track but skip the plate, rim and camera math.
    property bool customGeometry: false
    property color tint: M3Tokens.color.m3primary
    readonly property bool allowed: root.visible && root.width > 0 && root.height > 0
        && Number.isFinite(root.width) && Number.isFinite(root.height)
        && root.intensity > 0 && Number.isFinite(root.intensity)
        && M3Motion.spatialAmount > 0 && M3Motion.detailActiveFor(root)
    readonly property real progress: body.item ? body.item.amount : 0
    readonly property bool lifted: body.active
    readonly property real angle: body.item ? body.item.angle : 0
    readonly property real thickness: body.item ? body.item.thickness : 0
    property bool _playing: false
    property bool _pending: false
    property bool _mountPending: false
    property bool _ready: false
    property bool _closingPull: false
    readonly property real _contact: Number.isFinite(root.pull) ? Math.max(0, Math.min(1, root.pull)) : 0

    function play() {
        if (!root.open || root._contact || !M3Motion.travelEnabled || !M3Motion.perspective)
            return;
        // A panel's backing window may not be visible until the next polish.
        root._pending = true;
        Qt.callLater(root._start);
    }
    function _start() {
        root._mountPending = false;
        if (!root._pending)
            return;
        if (!root.allowed || !root.open || !M3Motion.perspective) {
            // Wait for initial layout or a late backing window. Explicitly
            // hiding a face or opting out must not replay a stale request.
            root._pending = root.open && root.visible && root.intensity > 0
                && M3Motion.perspective && M3Motion.travelEnabled
                && (M3Motion.spatialAmount > 0 || M3Motion.projecting);
            return;
        }
        root._pending = false;
        root._playing = true;
        if (body.item)
            body.item.raiseFace();
    }
    function _retire() {
        if (body.item && !body.item.busy && body.item.energy === 0 && !root._pending)
            root._playing = false;
    }
    function _followContact() {
        if (!root._contact)
            root._closingPull = false;
        if (!root._ready || !root.allowed || root._closingPull)
            return;
        if (root._contact) {
            root._pending = false;
            root._playing = true;
        }
        if (body.item)
            body.item.follow(root._contact);
    }
    on_ContactChanged: root._followContact()
    onAllowedChanged: {
        if (!root.allowed) {
            root._playing = false;
            // A Loader can hide and show its child while installing it in
            // the layout, before the first queued start. This is not a
            // cancellation. Once polished, every hide cancels a replay.
            if (!root._mountPending || !M3Motion.travelEnabled || !M3Motion.perspective)
                root._pending = false;
        } else {
            root._followContact();
            if (root._pending)
                Qt.callLater(root._start);
        }
    }
    onOpenChanged: {
        if (!root.open) {
            root._mountPending = false;
            root._pending = false;
            root._closingPull = root._ready && root._contact > 0;
            if (body.item)
                body.item.land();
        } else if (root._ready) {
            root._closingPull = false;
            root._followContact();
            root.play();
        }
    }
    Component.onCompleted: {
        root._ready = true;
        root._followContact();
        if (root.open && root.animateOnMount) {
            root.play();
            root._mountPending = root._pending;
        }
    }

    Loader {
        id: body

        anchors.fill: parent
        active: (root._playing || root.driven > 0) && root.allowed
        enabled: false
        sourceComponent: Item {
            id: plate

            property real energy: 0
            property real contact: 0
            readonly property bool busy: rise.running || fall.running || plate.contact > 0
            readonly property real amount: Math.min(1, Math.max(plate.energy, plate.contact, root.driven)
                * Math.min(1.25, M3Motion.spatialAmount * root.intensity))
            readonly property bool side: root.edge === "left" || root.edge === "right"
            readonly property real peakAngle: root.fullPage ? (plate.side ? 34 : 30) : (plate.side ? 24 : 38)
            readonly property real peakThickness: Math.min(M3Tokens.dp(root.fullPage ? 26 : 19), Math.min(width, height) * 0.19)
            readonly property real angle: plate.peakAngle * plate.amount
            readonly property real thickness: plate.peakThickness * plate.amount
            readonly property var matrices: root.customGeometry
                ? [Qt.matrix4x4(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)] : plate.project()
            readonly property Matrix4x4 facePose: Matrix4x4 { matrix: plate.matrices[0] }

            // All seven planes share a camera. Compute it once per pose.
            // A wide banner keeps the full primary angle. Only the cross-axis
            // slant tapers off, so a short line of text is never flattened.
            function project() {
                const x = Math.max(0.001, plate.width / 2), y = Math.max(0.001, plate.height / 2);
                const amount = plate.amount;
                const angle = plate.peakAngle * amount, thickness = plate.peakThickness * amount;
                const slant = Math.min(1, 1.6 * y / x);
                const pitch = (plate.side ? -4 * slant * amount : root.edge === "bottom"
                    ? -angle : angle) * Math.PI / 180;
                const yaw = (plate.side ? root.edge === "right" ? -angle : angle
                    : -8 * slant * amount) * Math.PI / 180;
                const cosX = Math.cos(pitch), sinX = Math.sin(pitch);
                const cosY = Math.cos(yaw), sinY = Math.sin(yaw);
                const lens = 1 / Math.max(840, Math.max(x, y) * 5.3);
                const fit = 1 - amount * (plate.side ? 0.115 : 0.085);
                const a = cosY * fit, b = sinX * sinY * fit, c = cosX * fit;
                const p = cosX * sinY * lens * fit, q = -sinX * lens * fit;
                const r = cosX * cosY * lens, t = sinX * cosY;

                // The lens keeps w positive, so extrema lie at one of the
                // eight corners. Recenter before resorting to uniform scaling.
                let left = 0, top = 0, right = 0, bottom = 0;
                for (let i = 0; i < 8; ++i) {
                    const u = i & 1 ? x : -x, v = i & 2 ? y : -y;
                    const z = i & 4 ? -thickness : 0;
                    const w = 1 + p * u + q * v - r * z;
                    const px = (a * u + sinY * z) / w, py = (b * u + c * v - t * z) / w;
                    left = Math.min(left, px);
                    right = Math.max(right, px);
                    top = Math.min(top, py);
                    bottom = Math.max(bottom, py);
                }
                const scale = Math.min(1, 2 * x / (right - left), 2 * y / (bottom - top));
                const cx = Math.max(-left * scale, Math.min(x, 2 * x - right * scale));
                const cy = Math.max(-top * scale, Math.min(y, 2 * y - bottom * scale));
                const result = [];
                for (let i = 0; i <= 6; ++i) {
                    const z = -thickness * i / 6;
                    const w = 1 - p * x - q * y - r * z;
                    result.push(Qt.matrix4x4(
                        a * scale + p * cx, q * cx, 0, cx * w + (sinY * z - a * x) * scale,
                        b * scale + p * cy, c * scale + q * cy, 0, cy * w - (b * x + c * y + t * z) * scale,
                        0, 0, 1, 0,
                        p, q, 0, w));
                }
                return result;
            }

            function raiseFace() {
                fall.stop();
                rise.stop();
                if (plate.energy >= 1) {
                    plate.land();
                    return;
                }
                rise.from = plate.energy;
                rise.start();
            }
            function follow(value) {
                if (value > 0) {
                    if (rise.running)
                        plate.land();
                    plate.contact = value;
                    if (plate.energy <= value) {
                        fall.stop();
                        plate.energy = 0;
                    }
                } else if (plate.contact > plate.energy) {
                    // Direct release gets a landing. A parent already
                    // easing its pull back to zero pays no second full tail.
                    plate.land();
                } else {
                    plate.contact = 0;
                }
            }
            function land() {
                rise.stop();
                fall.stop();
                plate.energy = Math.max(plate.energy, plate.contact);
                plate.contact = 0;
                if (plate.energy * Math.max(width, height) < 0.5) {
                    plate.energy = 0;
                    Qt.callLater(root._retire);
                    return;
                }
                fall.from = plate.energy;
                fall.duration = M3Motion.scaledDuration(M3Motion.spatialSpec(M3Motion.fast).duration * Math.sqrt(plate.energy));
                fall.start();
            }

            M3.EffectsAnim {
                id: rise
                target: plate
                property: "energy"
                speed: M3Motion.fast
                easing.bezierCurve: M3Motion.smoothContact
                to: 1
                onFinished: plate.land()
            }
            M3.EffectsAnim {
                id: fall
                target: plate
                property: "energy"
                to: 0
                easing.bezierCurve: M3Motion.smoothContact
                onFinished: Qt.callLater(root._retire)
            }

            // Only the narrow perimeter is painted. The rear rim is dark,
            // the rim nearest the face catches the current theme's accent.
            Repeater {
                model: root.customGeometry ? 0 : 6
                delegate: Rectangle {
                    id: slice
                    required property int index
                    readonly property real depth: (6 - index) / 6

                    anchors.fill: parent
                    color: "transparent"
                    radius: M3Tokens.resolvedRadius(root.radius, width, height)
                    border.width: Math.max(M3Tokens.size.divider, Math.ceil(plate.thickness / 6) + 1)
                    border.color: Qt.tint(root.tint, Qt.alpha(M3Tokens.color.m3shadow, slice.depth * 0.7))
                    opacity: Math.min(1, plate.amount * 4)
                    antialiasing: true
                    transform: Matrix4x4 { matrix: plate.matrices[6 - slice.index] }
                }
            }
        }
    }

    Item {
        id: front

        anchors.fill: parent
        transform: body.item && !root.customGeometry ? [body.item.facePose] : []
    }
}
