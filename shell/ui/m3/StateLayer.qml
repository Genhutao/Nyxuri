// Ripple geometry adapted from references/QmlMaterial/qml/visual/RippleShape.qml (MIT)
// to pure Qt6 Shapes + RadialGradient (zero Qt5Compat, zero offscreen FBO).
import QtQuick
import QtQuick.Shapes
import qs.commons

// Material 3 Expressive canonical interactive state layer.
// Enforces M3's single-state-layer rule: when rippleEnabled is true, press
// feedback is rendered exclusively by the expanding 10% ripple (tintLayer never
// double-stacks pressedOpacity on top of it).
// Uses a dual-stroke FocusIndicator with a separate 1dp contrast line.
Item {
    id: root

    property bool hovered: false
    property bool focused: false
    property bool pressed: false
    property bool dragged: false
    property bool selected: false
    property bool selectedEnabled: false
    property bool rippleEnabled: true
    property bool showFocusRing: true
    property bool focusInset: false

    property color color: M3Tokens.color.m3onSurface
    property color hoverColor: root.color
    property color focusColor: root.color
    property color pressedColor: root.color
    property color dragColor: root.color
    property color selectedColor: root.color
    // Optional lighting belongs to the existing tint, never a second overlay.
    property Gradient lighting: null

    property real hoverOpacity: M3Tokens.stateOpacity.hover
    property real focusOpacity: M3Tokens.stateOpacity.focus
    property real pressedOpacity: M3Tokens.stateOpacity.pressed
    property real dragOpacity: M3Tokens.stateOpacity.dragged
    property real selectedOpacity: M3Tokens.stateOpacity.selected

    // Corner inheritance: override explicitly or inherit from parent Rectangle.
    property real radius: root.parent && root.parent.radius !== undefined ? root.parent.radius : 0
    property real topLeftRadius: root.parent && root.parent.topLeftRadius !== undefined ? root.parent.topLeftRadius : root.radius
    property real topRightRadius: root.parent && root.parent.topRightRadius !== undefined ? root.parent.topRightRadius : root.radius
    property real bottomLeftRadius: root.parent && root.parent.bottomLeftRadius !== undefined ? root.parent.bottomLeftRadius : root.radius
    property real bottomRightRadius: root.parent && root.parent.bottomRightRadius !== undefined ? root.parent.bottomRightRadius : root.radius

    property real pressX: root.width / 2
    property real pressY: root.height / 2
    property real rippleProgress: 0
    property real rippleOpacity: 0
    readonly property real rippleRadius: root._endRadiusAtPress * root.rippleProgress
    readonly property real _rippleCenterX: root.pressX + (root.width * 0.5 - root.pressX) * root.rippleProgress * 0.45
    readonly property real _rippleCenterY: root.pressY + (root.height * 0.5 - root.pressY) * root.rippleProgress * 0.45
    property real _endRadiusAtPress: 0
    property bool _rippleHeld: false
    property bool _rippleExplicit: false
    property bool _staticHeld: false
    property bool _ready: false

    // Idle state layers allocate neither a ripple path nor animation groups.
    // A press while motion is disabled still has a tint.
    readonly property bool _rippleActive: root.rippleOpacity > 0
    readonly property bool _tintPressed: root.pressed && (root._staticHeld || !root.rippleEnabled || M3Motion.pressScale === 0)
    readonly property bool active: root.enabled && (root._tintPressed || root.dragged || root.hovered || root.focused || (root.selectedEnabled && root.selected))
    readonly property color activeColor: root._tintPressed ? root.pressedColor : root.dragged ? root.dragColor : root.hovered ? root.hoverColor : root.focused ? root.focusColor : (root.selectedEnabled && root.selected) ? root.selectedColor : root.color
    readonly property real activeOpacity: root._tintPressed ? root.pressedOpacity : root.dragged ? root.dragOpacity : root.hovered ? root.hoverOpacity : root.focused ? root.focusOpacity : root.selectedOpacity

    readonly property bool _isCircle: root.width > 0 && root.height > 0
        && Math.abs(root.width - root.height) <= 2
        && root.topLeftRadius >= Math.min(root.width, root.height) / 2 - 1

    readonly property real endRadius: {
        if (root._isCircle)
            return Math.min(root.width, root.height) / 2;
        const d1 = _distSq(0, 0);
        const d2 = _distSq(root.width, 0);
        const d3 = _distSq(0, root.height);
        const d4 = _distSq(root.width, root.height);
        return Math.sqrt(Math.max(d1, d2, d3, d4));
    }

    function _distSq(x, y) {
        const dx = root.pressX - x;
        const dy = root.pressY - y;
        return dx * dx + dy * dy;
    }

    function _clampCorner(value) {
        const cap = Math.max(0, Math.min(root.width, root.height) * 0.5);
        return Math.max(0, Math.min(cap, value));
    }

    function _beginRipple(x, y, explicit) {
        if (!root.rippleEnabled || !root.enabled || root.width <= 0 || root.height <= 0
                || root.pressedOpacity <= 0 || M3Motion.pressScale === 0 || !M3Motion.detailActiveFor(root))
            return;
        const cx = root._isCircle ? root.width / 2 : x;
        const cy = root._isCircle ? root.height / 2 : y;
        if (explicit && root._rippleHeld && !root._rippleExplicit) {
            root._rippleExplicit = true;
            root.pressX = cx;
            root.pressY = cy;
            root._endRadiusAtPress = Math.max(1, root.endRadius * 1.15);
            return;
        }
        root._rippleExplicit = explicit;
        root.pressX = cx;
        root.pressY = cy;
        if (rippleLoader.item)
            rippleLoader.item.stop();
        root._rippleHeld = true;
        root._endRadiusAtPress = Math.max(1, root.endRadius * 1.15);
        root.rippleProgress = 0.08;
        root.rippleOpacity = root.pressedOpacity;
        if (rippleLoader.item)
            rippleLoader.item.hold();
    }

    function startRipple(x, y) {
        root._beginRipple(x, y, true);
    }

    function finishRipple() {
        if (!root._rippleHeld)
            return;
        root._rippleHeld = false;
        root._rippleExplicit = false;
        if (rippleLoader.item && root._rippleActive)
            rippleLoader.item.release();
        else
            root.clearRipple();
    }

    function clearRipple() {
        if (rippleLoader.item)
            rippleLoader.item.stop();
        // A preference change during a hold must not release the button or
        // restart a ripple when motion is restored before pointer-up.
        if (root.pressed && (!root.rippleEnabled || M3Motion.pressScale === 0))
            root._staticHeld = true;
        root._rippleHeld = false;
        root._rippleExplicit = false;
        root.rippleProgress = 0;
        root.rippleOpacity = 0;
    }

    onRippleOpacityChanged: {
        if (root.rippleOpacity <= 0 && !root._rippleHeld)
            root.rippleProgress = 0;
    }

    function _enableAnimations() {
        root._ready = true;
    }
    Component.onCompleted: Qt.callLater(root._enableAnimations)

    onPressedChanged: {
        root._staticHeld = root.pressed && (!root.rippleEnabled || M3Motion.pressScale === 0);
        if (!root.rippleEnabled)
            return;
        if (root.pressed) {
            if (!root._rippleHeld)
                root._beginRipple(root.width / 2, root.height / 2, false);
        } else if (root._rippleHeld) {
            root.finishRipple();
        }
    }

    FocusIndicator {
        active: root.showFocusRing && root.enabled && root.focused
        inset: root.focusInset
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
    }

    Rectangle {
        id: tintLayer
        anchors.fill: parent
        color: root.activeColor
        gradient: root.lighting
        // Crossfade back to hover/focus as the ripple fades. The two
        // layers together never exceed the stronger state opacity.
        property real strength: root.active ? root.activeOpacity : 0
        readonly property real coverage: root._rippleActive ? Math.min(1, root.rippleOpacity / Math.max(0.001, root.pressedOpacity)) : 0
        opacity: Math.min(1, strength * M3Tokens.stateLayerScale) * (1 - coverage)
        radius: root.radius
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius

        Behavior on strength {
            enabled: root._ready && root.enabled && M3Motion.detailActiveFor(root)
            EffectsAnim {
                speed: M3Motion.fast
            }
        }
    }

    // Pure Qt6 Shape + RadialGradient rounded-rect ripple (zero FBO / zero Qt5Compat).
    Loader {
        id: rippleLoader
        anchors.fill: parent
        active: root._rippleActive
        sourceComponent: rippleShapeComp
    }

    Component {
        id: rippleShapeComp

        Shape {
            id: rippleShape
            anchors.fill: parent
            asynchronous: false
            preferredRendererType: Shape.CurveRenderer
            opacity: Math.min(1, root.rippleOpacity * M3Tokens.stateLayerScale)
            readonly property bool available: root.rippleEnabled && root.enabled
                && root.width > 0 && root.height > 0 && M3Motion.pressScale > 0 && M3Motion.detailActiveFor(root)

            onAvailableChanged: {
                if (!rippleShape.available)
                    root.clearRipple();
            }

            function hold() {
                rippleHoldAnim.start();
            }

            function release() {
                rippleHoldAnim.stop();
                rippleReleaseAnim.start();
            }

            function stop() {
                rippleHoldAnim.stop();
                rippleReleaseAnim.stop();
            }

            Component.onCompleted: {
                if (root._rippleHeld)
                    rippleShape.hold();
            }

            NumberAnimation {
                id: rippleHoldAnim
                target: root
                property: "rippleProgress"
                to: 0.45
                duration: M3Motion.scaledDuration(M3Motion.rippleHoldDuration)
                easing.type: Easing.OutCubic
            }

            ParallelAnimation {
                id: rippleReleaseAnim

                NumberAnimation {
                    target: root
                    property: "rippleProgress"
                    to: 1.0
                    duration: M3Motion.scaledDuration(M3Motion.rippleReleaseDuration)
                    easing.type: Easing.OutCubic
                }

                SequentialAnimation {
                    PauseAnimation {
                        duration: M3Motion.scaledDuration(M3Motion.rippleFadeDelay)
                    }
                    NumberAnimation {
                        target: root
                        property: "rippleOpacity"
                        to: 0
                        duration: M3Motion.scaledDuration(M3Motion.rippleFadeDuration)
                        easing.type: Easing.OutCubic
                    }
                }
            }

            readonly property real tl: root._clampCorner(root.topLeftRadius)
            readonly property real tr: root._clampCorner(root.topRightRadius)
            readonly property real br: root._clampCorner(root.bottomRightRadius)
            readonly property real bl: root._clampCorner(root.bottomLeftRadius)

            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                // Non-transparent fillColor prevents Qt6 GeometryRenderer fallback from
                // culling the fill pass when fillGradient is active (invisible on GPU RHI,
                // masked by software offscreen backend).
                fillColor: Qt.alpha(root.pressedColor, 1.0)
                fillGradient: RadialGradient {
                    centerX: root._rippleCenterX
                    centerY: root._rippleCenterY
                    centerRadius: Math.max(0.5, root.rippleRadius)
                    focalX: root._rippleCenterX
                    focalY: root._rippleCenterY

                    GradientStop {
                        position: 0.0
                        color: root.pressedColor
                    }
                    GradientStop {
                        position: 0.65
                        color: root.pressedColor
                    }
                    GradientStop {
                        position: 0.95
                        color: Qt.alpha(root.pressedColor, 0.0)
                    }
                    GradientStop {
                        position: 1.0
                        color: Qt.alpha(root.pressedColor, 0.0)
                    }
                }

                startX: rippleShape.tl
                startY: 0

                PathLine {
                    x: root.width - rippleShape.tr
                    y: 0
                }
                PathArc {
                    x: root.width
                    y: rippleShape.tr
                    radiusX: rippleShape.tr
                    radiusY: rippleShape.tr
                }
                PathLine {
                    x: root.width
                    y: root.height - rippleShape.br
                }
                PathArc {
                    x: root.width - rippleShape.br
                    y: root.height
                    radiusX: rippleShape.br
                    radiusY: rippleShape.br
                }
                PathLine {
                    x: rippleShape.bl
                    y: root.height
                }
                PathArc {
                    x: 0
                    y: root.height - rippleShape.bl
                    radiusX: rippleShape.bl
                    radiusY: rippleShape.bl
                }
                PathLine {
                    x: 0
                    y: rippleShape.tl
                }
                PathArc {
                    x: rippleShape.tl
                    y: 0
                    radiusX: rippleShape.tl
                    radiusY: rippleShape.tl
                }
            }
        }
    }
}
