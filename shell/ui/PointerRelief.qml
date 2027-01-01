pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui.m3 as M3

// Fork & Trim: DesktopCardRelief. Observe the stationary surface, never
// transform its children. One passive contact and one untextured plate.
Item {
    id: root

    // A RevealContainer supplies a reversible clock, including for
    // controller-only drawers. A custom host can bind both values directly.
    property Item reveal: null
    property bool tracking: !reveal || reveal.settled
    property real radius: M3Tokens.shape.extraLarge
    property real transition: reveal && !reveal.fadeOnly ? M3Motion.revealDepth(transfer) : 0
    property real transfer: !reveal ? 0.5 : reveal.revealMode === "slide" ? reveal.visualProgress : reveal.visualOpacity
    property string originEdge: reveal ? reveal.originEdge : "top"
    readonly property bool allowed: M3Motion.detailActiveFor(root) && root.enabled
        && M3Motion.spatialAmount > 0 && root.width > 1 && root.height > 1
    readonly property bool canFollow: root.allowed && M3Motion.pointerAmount > 0
    readonly property bool engaged: pointer.enabled && pointer.hovered
    onCanFollowChanged: if (!canFollow) root.reset()
    readonly property bool moving: follow.running
    readonly property bool materialActive: material.active
    // Arrival and pointer share a single rotation. Interpolate the vector
    // (not Euler angles) so a pointer on the opposite edge passes through flat.
    readonly property real _pitchX: (_x * _level * M3Motion.pointerAmount * (1 - arrival)
        + arrival * _direction.x * M3Motion.spatialAmount)
    readonly property real _pitchY: (_y * _level * M3Motion.pointerAmount * (1 - arrival)
        + arrival * _direction.y * M3Motion.spatialAmount)
    // Qt projects around a 1024-unit camera. Limit the apparent shift
    // of an outer corner to roughly four logical pixels even on ultrawides.
    readonly property real _span: Math.max(1, Math.hypot(width, height))
    readonly property real tiltAngle: M3Motion.planeAngle(_span,
        Math.hypot(_pitchX, _pitchY) / 1.5, Math.min(3.6, 900000 / (_span * _span)), 1)
    readonly property real arrival: entrance.running && root.allowed
        ? M3Motion.turnPose(_clock, _start, 1) : 0
    property real _clock: 1
    property real _start: 0
    property point _prior
    property point _priorLight
    property point _edge
    readonly property real _blend: _start > 0 && _clock < 0.4
        ? M3Motion.turnPose(_clock, 0, 1) : 1
    function mixPoint(from, to) {
        return Qt.point(from.x + (to.x - from.x) * _blend, from.y + (to.y - from.y) * _blend);
    }
    readonly property point _direction: mixPoint(_prior, _edge)
    readonly property point _glint: {
        const edge = entrance.running ? _edge : Qt.point(_sourceX, _sourceY);
        const next = Qt.point(Math.abs(edge.x) === 1 ? edge.x : _along,
            Math.abs(edge.y) === 1 ? edge.y : _along);
        return entrance.running ? mixPoint(_priorLight, next) : next;
    }

    // Hosts without an existing progress track can cue a cold arrival.
    // Repeated requests continue from the pose already on screen.
    function arrive() {
        if (!root.allowed || !M3Motion.perspective)
            return;
        const pose = root.arrival;
        // Qt value-type references can change when stop() notifies bindings.
        // Copy both coordinates while the old track still owns the light.
        const previous = Qt.point(root._direction.x, root._direction.y);
        const light = Qt.point(root._glint.x, root._glint.y);
        entrance.stop();
        root._prior = previous;
        root._priorLight = light;
        root._edge = Qt.point(root._sourceX, root._sourceY);
        root._start = pose;
        root._clock = 0;
        entrance.start();
    }
    onAllowedChanged: if (!allowed) entrance.stop()
    M3.EffectsAnim {
        id: entrance
        target: root
        property: "_clock"
        from: 0
        to: 1
        duration: M3Motion.scaledDuration(M3Motion.spatialSpec(M3Motion.normal).duration)
        easing.bezierCurve: M3Motion.linearClock
    }

    property real _x: 0
    property real _y: 0
    property real _level: 0
    property point _target: Qt.point(0, 0)
    property bool _shaderError: false
    readonly property real _passage: root.allowed
        ? Math.max(0, Math.min(1, Math.max(root.transition, root.arrival) * M3Motion.spatialAmount)) : 0
    readonly property real _energy: Math.min(1, root._level * M3Motion.pointerAmount)
    readonly property real _sourceX: originEdge === "left" ? -1 : originEdge === "right" ? 1 : -0.32
    readonly property real _sourceY: originEdge === "bottom" ? 1 : originEdge === "top" ? -1 : -0.32
    // Move the glint along the seam while the two faces change hands.
    // A reversal uses the host's existing progress, without a second timer.
    readonly property real _along: 1.7 * (Math.max(0, Math.min(1, arrival > 0 ? _clock : transfer)) - 0.5)
    readonly property real _lightX: _x * (1 - _passage) + _passage * _glint.x
    readonly property real _lightY: _y * (1 - _passage) + _passage * _glint.y

    function sample() {
        if (!root.engaged || !pointer.parent || pointer.point.pressedButtons !== Qt.NoButton)
            return;
        const p = root.mapFromItem(pointer.parent, pointer.point.position);
        root._target = Qt.point(Math.max(-1, Math.min(1, 2 * p.x / width - 1)),
            Math.max(-1, Math.min(1, 2 * p.y / height - 1)));
    }

    // Exact exponential response in seconds. Keep the last direction on
    // leave, settle to zero and stop requesting frames at either endpoint.
    function approach(value, goal, gain) {
        return Math.abs(value - goal) < 0.001 ? goal : value + (goal - value) * gain;
    }
    function advance(seconds) {
        const dt = Math.min(0.05, Math.max(0.001, seconds)) * M3Motion.speedScale;
        if (root.engaged) {
            const gain = 1 - Math.exp(-38 * dt);
            root._x = root.approach(root._x, root._target.x, gain);
            root._y = root.approach(root._y, root._target.y, gain);
        }
        root._level = root.approach(root._level, root.engaged ? 1 : 0,
            1 - Math.exp(-(root.engaged ? 32 : 24) * dt));
    }
    function reset() {
        root._level = 0;
        root._x = root._y = 0;
        root._target = Qt.point(0, 0);
    }

    HoverHandler {
        id: pointer
        // Qt can suppress hover on a lower sibling MouseArea even when
        // blocking is false. Observe their common ancestor instead.
        parent: root.parent
        target: null
        blocking: false
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        enabled: root.canFollow && root.tracking
        onPointChanged: root.sample()
        onHoveredChanged: root.sample()
    }

    FrameAnimation {
        id: follow
        running: root.canFollow && (root.engaged
            ? (root._x !== root._target.x || root._y !== root._target.y || root._level !== 1)
            : root._level !== 0)
        onTriggered: root.advance(frameTime)
    }

    Loader {
        id: material
        anchors.fill: parent
        enabled: false
        active: root.allowed && (root._energy > 0 || root._passage > 0)
        transform: Rotation {
            origin.x: root.width / 2
            origin.y: root.height / 2
            axis.x: -root._pitchY
            axis.y: root._pitchX || root._pitchY ? root._pitchX : 1
            axis.z: 0
            angle: root.tiltAngle
        }
        sourceComponent: !root._shaderError && GraphicsInfo.api !== GraphicsInfo.Unknown
            && GraphicsInfo.api !== GraphicsInfo.Null && GraphicsInfo.api !== GraphicsInfo.Software
            && GraphicsInfo.api !== GraphicsInfo.OpenVG ? optical : simple
    }

    Component {
        id: optical
        ShaderEffect {
            readonly property vector4d frame: Qt.vector4d(width, height,
                M3Tokens.resolvedRadius(root.radius, width, height), M3Tokens.size.divider)
            readonly property vector4d contact: Qt.vector4d(root._lightX, root._lightY, root._energy, root._passage)
            readonly property color primary: M3Tokens.color.m3primary
            readonly property color accent: M3Tokens.color.m3tertiary
            mesh: GridMesh { resolution: Qt.size(4, 1) }
            vertexShader: Qt.resolvedUrl("shaders/qsb/pointer_relief.vert.qsb")
            fragmentShader: Qt.resolvedUrl("shaders/qsb/pointer_relief.frag.qsb")
            onStatusChanged: if (status === ShaderEffect.Error) root._shaderError = true
        }
    }

    Component {
        id: simple
        Rectangle {
            radius: M3Tokens.resolvedRadius(root.radius, width, height)
            opacity: Math.max(root._energy, root._passage)
            border.width: M3Tokens.size.divider
            border.color: Qt.alpha(M3Tokens.color.m3primary, 0.27 + 0.13 * root._passage)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5 + 0.47 * root._lightX; color: Qt.alpha(M3Tokens.color.m3primary, 0.04) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }
}
