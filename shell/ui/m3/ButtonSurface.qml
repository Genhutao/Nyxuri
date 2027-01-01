// Modeled on references/QmlMaterial/qml/button/ButtonSurface.qml (MIT).
import QtQuick
import qs.commons

// Shared morphing interactive surface shell for M3 buttons, icon buttons,
// and chips. Bundles MorphSurface + Elevation + StateLayer + dual-stroke
// FocusIndicator so individual controls stay thin and declarative.
MorphSurface {
    id: root

    property bool hovered: false
    property bool focused: false
    property bool pressed: false
    property bool selected: false
    property bool selectedEnabled: false
    property color stateLayerColor: M3Tokens.color.m3onSurface
    property bool rippleEnabled: true
    property bool showFocusRing: true
    property MouseArea contactArea: null
    property Item motionGlyph: null
    property int _activationKey: 0
    readonly property bool keyHeld: root._activationKey !== 0

    // Match the pointer's press/release feedback without changing the
    // activation-on-keydown contract or firing again on key auto-repeat.
    function pressKey(event) {
        if (!root.enabled || (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter))
            return false;
        event.accepted = true;
        if (event.isAutoRepeat || root.keyHeld)
            return false;
        root._activationKey = event.key;
        return true;
    }

    function releaseKey(event) {
        if (event.key !== root._activationKey)
            return;
        event.accepted = true;
        if (!event.isAutoRepeat)
            root._activationKey = 0;
    }

    onFocusedChanged: {
        if (!root.focused) {
            root._activationKey = 0;
            root._removePose();
            pressMotion.stop();
            root.renderedSymbolScale = 1;
        }
    }
    onEnabledChanged: if (!root.enabled) root._activationKey = 0
    onVisibleChanged: if (!root.visible) root._activationKey = 0

    // Nyxuri Variant: compress the symbol only. Never scale the hit target,
    // label text, focus ring, or a full-width row.
    readonly property real symbolScale: root.enabled && root.pressed ? 1 - 0.08 * M3Motion.pressScale : 1
    property real renderedSymbolScale: 1
    readonly property bool _symbolMotion: root.motionGlyph && root.motionGlyph.visible
        && M3Motion.pressScale > 0 && root._detailsActive()

    // Share the control's existing Window attachment. In standalone bars
    // the pointer belongs to this surface itself. Reading an enclosing
    // layout's visibility while it mounts can re-enter the glyph binding.
    function _detailsActive() {
        return root.enabled && root.visible && (!root.contactArea || root.contactArea.enabled)
            && M3Motion.detailActiveFor(root.contactArea?.parent || root);
    }

    // Stop a running release too. Disabling a Behavior alone would let its
    // spring finish after the user has turned motion off.
    function _syncSymbolScale() {
        pressMotion.stop();
        if (!root._symbolMotion || !root._ready) {
            root.renderedSymbolScale = root._symbolMotion ? root.symbolScale : 1;
        } else if (root.renderedSymbolScale !== root.symbolScale) {
            pressMotion.to = root.symbolScale;
            pressMotion.start();
        }
    }
    onSymbolScaleChanged: root._syncSymbolScale()
    on_SymbolMotionChanged: root._syncSymbolScale()
    SpatialAnim {
        id: pressMotion

        target: root
        property: "renderedSymbolScale"
        speed: M3Motion.fast
    }

    // Only a hovered symbol gets a transform, after its pixel-snap Translate.
    // Plain labels, corners, focus rings and the pointer plane remain flat.
    property var _pose: null
    readonly property bool _requestPose: (root.hovered || ((root.keyHeld || !!root.contactArea?.pressed)
        && M3Motion.pressScale > 0)) && root.width > 0
        && root.height > 0 && root._detailsActive() && M3Motion.pointerAmount > 0
    shadowBias: root.elevation > 0 && root._pose ? root._pose.dx * root._pose.strength : 0

    function _removePose() {
        const pose = root._pose;
        if (!pose)
            return;
        root._pose = null;
        pose.response.stop();
        const glyph = pose.glyph;
        if (glyph && glyph.transform.length >= 2 && glyph.transform[glyph.transform.length - 1] === pose.shift
            && glyph.transform[glyph.transform.length - 2] === pose) {
            glyph.transform.pop();
            glyph.transform.pop();
        }
        pose.destroy();
    }

    on_RequestPoseChanged: {
        if (root._requestPose && !root._pose) {
            const glyph = root.motionGlyph && root.motionGlyph.visible ? root.motionGlyph : null;
            root._pose = poseTemplate.createObject(root, {glyph, strength: M3Motion.projecting ? 1 : 0});
            if (glyph) {
                glyph.transform.push(root._pose);
                glyph.transform.push(root._pose.shift);
            }
        }
        if (root._pose)
            root._pose.follow(root._requestPose);
    }

    Component {
        id: poseTemplate

        Rotation {
            id: pose

            required property Item glyph
            property real strength: 0
            property point sample: Qt.point(0, 0)
            readonly property bool down: root.pressed && M3Motion.pressScale > 0
            onDownChanged: if (root._pose === pose) pose.follow(pose.down)
            readonly property bool available: root.width > 0 && root.height > 0
                && root._detailsActive() && M3Motion.pointerAmount > 0
            readonly property point contact: root.contactArea && root.contactArea.containsMouse && !root.keyHeld
                ? Qt.point(2 * (root.contactArea.mouseX + root.contactArea.x) / Math.max(1, root.width) - 1,
                    2 * (root.contactArea.mouseY + root.contactArea.y) / Math.max(1, root.height) - 1) : Qt.point(0, 0)
            onContactChanged: if (root._requestPose) pose.sample = pose.contact
            readonly property real dx: Math.max(-1, Math.min(1, pose.sample.x))
            readonly property real dy: Math.max(-1, Math.min(1, pose.sample.y))
            readonly property real responseScale: pose.glyph ? Math.max(0, Math.min(1, 5 * pose.glyph.scale - 4)) : 1
            readonly property real lift: pose.glyph ? Math.min(M3Tokens.dp(2), pose.glyph.width * 0.075)
                * pose.strength * pose.responseScale * M3Motion.pointerAmount : 0
            readonly property Translate shift: Translate {
                x: pose.dx * pose.lift
                y: (pose.dy * 0.7 - 0.3) * pose.lift
            }

            origin.x: pose.glyph ? pose.glyph.width / 2 : 0
            origin.y: pose.glyph ? pose.glyph.height / 2 : 0
            axis.x: 0.35 - pose.dy * 0.75
            axis.y: pose.dx
            axis.z: 0
            angle: pose.glyph && pose.available ? M3Motion.planeAngle(pose.glyph.width,
                Math.min(1, Math.hypot(axis.x, axis.y)) * pose.strength * pose.responseScale, 12, M3Motion.pointerAmount) : 0

            // The highlight never exceeds the state's M3 opacity. It moves
            // across the face by redistributing that opacity toward the pointer.
            readonly property real shade: Math.min(1, M3Motion.pointerAmount * (0.3 + 0.7 * pose.strength))
            readonly property Gradient ramp: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {
                    position: 0
                    color: Qt.alpha(root.stateLayerColor, root.stateLayerColor.a * (1 - pose.shade * (0.45 + 0.35 * pose.dx)))
                }
                GradientStop { position: 0.5 + 0.42 * pose.dx; color: root.stateLayerColor }
                GradientStop {
                    position: 1
                    color: Qt.alpha(root.stateLayerColor, root.stateLayerColor.a * (1 - pose.shade * (0.45 - 0.35 * pose.dx)))
                }
            }
            readonly property EffectsAnim response: EffectsAnim {
                target: pose
                property: "strength"
                speed: M3Motion.fast
                onFinished: pose.settled()
            }
            // A single entrance lifts the glyph. Rest flat under a stationary
            // pointer. Only a new press can lift it again without a re-entry.
            function settled() {
                if (!root._requestPose)
                    root._removePose();
                else if (pose.strength > 0 && !pose.down)
                    pose.follow(false);
            }
            function follow(rise) {
                if (!pose.available) {
                    root._removePose();
                    return;
                }
                if (root._requestPose)
                    pose.sample = pose.contact;
                const target = rise && root._requestPose && pose.glyph ? 1 : 0;
                const contact = target && pose.down && pose.strength < 0.4;
                if (!contact && pose.response.running && pose.response.to === target)
                    return;
                pose.response.stop();
                // Even a press and release in the same frame has a visible
                // contact. The return always starts at the displayed angle.
                if (contact)
                    pose.strength = 0.4;
                pose.response.from = pose.strength;
                pose.response.to = target;
                if (pose.strength !== target)
                    pose.response.start();
                else
                    pose.settled();
            }
            onAvailableChanged: if (!pose.available && root._pose === pose) root._removePose()
        }
    }

    function startRipple(x, y) {
        stateLayer.startRipple(x, y);
    }

    function finishRipple() {
        stateLayer.finishRipple();
    }

    function clearRipple() {
        stateLayer.clearRipple();
    }

    animateRadius: root.enabled && M3Motion.pressScale > 0
    radiusAnimSpeed: M3Motion.fast

    StateLayer {
        id: stateLayer

        anchors.fill: parent
        enabled: root.enabled
        color: root.stateLayerColor
        lighting: root._pose ? root._pose.ramp : null
        hovered: root.hovered
        focused: root.focused
        pressed: root.pressed
        selected: root.selected
        selectedEnabled: root.selectedEnabled
        rippleEnabled: root.rippleEnabled
        showFocusRing: root.showFocusRing
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
    }
}
