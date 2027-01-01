import QtQuick
import qs.commons

// Material 3 Expressive unified birth-law container.
// Implements the four birth-law rules (origin, growth, material continuity,
// cheapest sufficient mechanism) with strict Spatial/Effects separation:
// - spatialProgress: SpatialAnim (expressive/standard on enter, 200ms
//   emphasized-accelerate exit with zero overshoot on close).
// - effectsProgress: EffectsAnim (critically damped zeta=1.0, never overshoots).
// Pure QML, zero Quickshell / qs.services / QtQuick.Controls dependencies.
Item {
    id: root

    // Intent toggle. Supports both mount-open (open: true on creation) and
    // resident windows (open: false initially).
    property bool open: false
    // A resident surface can join an already-open session without replaying
    // its entrance. Later open changes always follow the current motion policy.
    property bool animateOnMount: true
    // Origin edge/corner/center:
    // "top" | "bottom" | "left" | "right" | "topLeft" | "topRight" |
    // "bottomLeft" | "bottomRight" | "center"
    property string originEdge: "top"
    // Mechanism:
    // - "grow"   : edge-offset + subtle anchor scale + decoupled Effects fade
    // - "slide"  : edge-docked drawer slide without fading by default
    // - "expand" : primary-axis clipped expansion from originEdge
    property string revealMode: "grow"
    property int speed: M3Motion.normal
    property string schemeOverride: ""

    property real slideDistance: M3Tokens.spacing.medium
    property real collapsedScale: 0.94
    // Peak pitch of a grow reveal, about its actual source edge.
    // The window itself, input region and final resting plane stay fixed.
    property real entryTilt: 7
    property bool fadeOnSlide: false
    property bool fadeEnabled: true
    // Material continuity hook: interpolate corner radius from trigger capsule
    // to target surface when both >= 0.
    property real sourceRadius: -1
    property real targetRadius: -1
    // When true, skip transforming contentHost and expose spatialProgress /
    // effectsProgress for custom multi-card or skirted surfaces.
    property bool controllerOnly: false

    default property alias contentData: contentHost.data

    readonly property string phase: (!root._completed && root.open) ? "opening" : root._phase
    readonly property bool presented: root.phase !== "closed"
    readonly property bool settled: root.phase === "open"
    readonly property real spatialProgress: root._spatial
    readonly property real effectsProgress: root._effects
    // Controllers keep the raw lifecycle progress above. For presentation,
    // use these values to avoid translating hidden drawers into view during
    // a fade. A slide must cover the entire distance to its docking edge.
    readonly property bool fadeOnly: !M3Motion.travelEnabled || root._fadeTransition
    readonly property real visualProgress: root.fadeOnly ? 1
        : root.revealMode === "grow" ? 1 - (1 - root._spatial) * M3Motion.travelScale : root._spatial
    readonly property real visualOpacity: !root.presented ? 0
        : root._shouldFade ? Math.max(0, Math.min(1, root._effects)) : 1
    readonly property real planeAngle: root.controllerOnly || root.fadeOnly || root.revealMode !== "grow"
        || !root.visible || !root.presented || root.settled ? 0
        : M3Motion.planeAngle(Math.max(root.width, root.height), M3Motion.revealDepth(root._spatial), root.entryTilt)
    readonly property real animatedRadius: (root.sourceRadius >= 0 && root.targetRadius >= 0)
        ? Math.max(0, root.sourceRadius + (root.targetRadius - root.sourceRadius) * Math.max(0, root.visualProgress))
        : root.targetRadius

    readonly property int resolvedTransformOrigin: {
        switch (root.originEdge) {
        case "bottom":
            return Item.Bottom;
        case "left":
            return Item.Left;
        case "right":
            return Item.Right;
        case "topLeft":
            return Item.TopLeft;
        case "topRight":
            return Item.TopRight;
        case "bottomLeft":
            return Item.BottomLeft;
        case "bottomRight":
            return Item.BottomRight;
        case "center":
            return Item.Center;
        default:
            return Item.Top;
        }
    }

    signal opened()
    signal closed()

    property real _spatial: 0
    property real _effects: 0
    property string _phase: "closed"
    property bool _targetOpen: false
    property bool _completed: false
    property bool _waitingSpatial: false
    property bool _waitingEffects: false
    property bool _fadeTransition: false
    readonly property int _motionMode: !M3Motion.enabled ? 0 : M3Motion.travelEnabled ? 2 : 1

    readonly property bool _isHorizontalEdge: root.originEdge === "left" || root.originEdge === "right"
    readonly property bool _isTopEdge: root.originEdge === "top" || root.originEdge === "topLeft" || root.originEdge === "topRight"
    readonly property bool _isBottomEdge: root.originEdge === "bottom" || root.originEdge === "bottomLeft" || root.originEdge === "bottomRight"
    readonly property bool _isLeftEdge: root.originEdge === "left" || root.originEdge === "topLeft" || root.originEdge === "bottomLeft"
    readonly property bool _isRightEdge: root.originEdge === "right" || root.originEdge === "topRight" || root.originEdge === "bottomRight"
    readonly property bool _shouldFade: root.fadeOnly || (root.revealMode === "slide"
        ? root.fadeOnSlide : root.fadeEnabled)

    implicitWidth: contentHost.childrenRect.width
    implicitHeight: contentHost.childrenRect.height
    clip: !root.controllerOnly && root.revealMode === "expand"

    function _tryFinalize() {
        if (root._waitingSpatial || root._waitingEffects || root._targetOpen !== root.open)
            return;
        const target = root._targetOpen ? "open" : "closed";
        if (root._phase === target)
            return;
        root._spatial = root._targetOpen ? 1 : 0;
        root._effects = root._spatial;
        root._phase = target;
        root._fadeTransition = false;
        if (target === "open")
            root.opened();
        else
            root.closed();
    }

    // Nyxuri Variant: reverse from the sampled position, shortening each
    // independent spring by remaining distance. A nearly-complete reversal
    // should not keep an empty window mounted for another full entrance.
    function _portion(distance) {
        return Math.min(1, Math.sqrt(Math.abs(distance)));
    }

    function _applyTarget(nextOpen, instant) {
        root._waitingSpatial = false;
        root._waitingEffects = false;
        spatialAnim.stop();
        effectsAnim.stop();
        root._targetOpen = nextOpen;
        root._phase = nextOpen ? "opening" : "closing";

        if (instant || !M3Motion.enabled) {
            root._tryFinalize();
            return;
        }

        const target = nextOpen ? 1 : 0;
        root._fadeTransition = root.fadeOnly;
        const spatialDistance = Math.abs(root._spatial - target);
        const effectsDistance = Math.abs(root._effects - target);
        root._waitingSpatial = !root.fadeOnly && spatialDistance > 0.0001;
        root._waitingEffects = root._shouldFade && effectsDistance > 0.0001;

        if (root._waitingSpatial) {
            spatialAnim.portion = root._portion(spatialDistance);
            spatialAnim.from = root._spatial;
            spatialAnim.to = target;
            spatialAnim.start();
        } else {
            root._spatial = target;
        }

        if (root._waitingEffects) {
            effectsAnim.portion = root._portion(effectsDistance);
            effectsAnim.from = root._effects;
            effectsAnim.to = target;
            effectsAnim.start();
        } else {
            root._effects = root._shouldFade ? target : 1;
        }
        root._tryFinalize();
    }

    onOpenChanged: {
        if (root._completed)
            root._applyTarget(root.open, false);
    }

    // If a preference changes mid-flight, honour motion reduction now.
    // Keep that fade until it settles, even if motion is re-enabled before
    // the final frame. This prevents a second slide and stale close signals.
    on_MotionModeChanged: {
        if (!root._completed || (root._phase !== "opening" && root._phase !== "closing"))
            return;
        if (!M3Motion.enabled) {
            root._applyTarget(root.open, true);
        } else if (!M3Motion.travelEnabled && !root._fadeTransition) {
            if (root.revealMode === "slide" && !root.fadeOnSlide)
                root._effects = Math.max(0, Math.min(1, root._spatial));
            root._fadeTransition = true;
            root._applyTarget(root.open, false);
        }
    }

    // Pass a bound method to Qt so destruction of a Loader's content also
    // cancels its deferred entrance. A closure can outlive its QML context.
    function _startMountedReveal() {
        if (root._completed && root.open && root._phase === "opening" && !root._waitingSpatial && !root._waitingEffects)
            root._applyTarget(true, false);
    }

    Component.onDestruction: root._completed = false
    Component.onCompleted: {
        root._completed = true;
        if (!root.open)
            return;
        if (!root.animateOnMount || !M3Motion.enabled) {
            root._applyTarget(true, true);
        } else {
            root._targetOpen = true;
            root._phase = "opening";
            Qt.callLater(root._startMountedReveal);
        }
    }

    SpatialAnim {
        id: spatialAnim
        target: root
        property: "_spatial"
        speed: root.speed
        // Long edge slides use restrained springs unless explicitly set.
        schemeOverride: !root.schemeOverride && root.revealMode === "slide" ? "standard" : root.schemeOverride
        property real portion: 1
        duration: M3Motion.scaledDuration(spatialAnim._spec.duration * spatialAnim.portion)
        exiting: !root._targetOpen
        onFinished: {
            if (!root._waitingSpatial)
                return;
            root._spatial = root._targetOpen ? 1 : 0;
            root._waitingSpatial = false;
            root._tryFinalize();
        }
    }

    EffectsAnim {
        id: effectsAnim
        target: root
        property: "_effects"
        property real portion: 1
        duration: M3Motion.scaledDuration(effectsAnim._spec.duration * effectsAnim.portion)
        speed: root._targetOpen
            ? (root.speed === M3Motion.slow ? M3Motion.normal : M3Motion.fast)
            : M3Motion.fast
        onFinished: {
            if (!root._waitingEffects)
                return;
            root._effects = root._targetOpen ? 1 : 0;
            root._waitingEffects = false;
            root._tryFinalize();
        }
    }

    Item {
        id: contentHost
        anchors.fill: parent

        visible: root.controllerOnly || root.presented
        opacity: root.controllerOnly || !root._shouldFade ? 1 : root.visualOpacity

        scale: (root.controllerOnly || root.fadeOnly || root.revealMode !== "grow")
            ? 1
            : root.collapsedScale + (1 - root.collapsedScale) * root.visualProgress

        transformOrigin: root.resolvedTransformOrigin

        transform: [
            Scale {
                origin.x: root._isRightEdge ? contentHost.width : (root._isLeftEdge ? 0 : contentHost.width / 2)
                origin.y: root._isBottomEdge ? contentHost.height : (root._isTopEdge ? 0 : contentHost.height / 2)
                xScale: (!root.controllerOnly && !root.fadeOnly && root.revealMode === "expand" && root._isHorizontalEdge)
                    ? Math.max(0, root._spatial)
                    : 1
                yScale: (!root.controllerOnly && !root.fadeOnly && root.revealMode === "expand" && !root._isHorizontalEdge)
                    ? Math.max(0, root._spatial)
                    : 1
            },
            Translate {
                x: {
                    if (root.controllerOnly || root.fadeOnly || root.originEdge === "center")
                        return 0;
                    const inv = 1 - root.visualProgress;
                    if (root.revealMode === "grow") {
                        if (root.originEdge === "left")
                            return -root.slideDistance * inv;
                        if (root.originEdge === "right")
                            return root.slideDistance * inv;
                        return 0;
                    }
                    if (root.revealMode === "slide") {
                        const dist = root.width + M3Tokens.spacing.small;
                        if (root.originEdge === "left")
                            return -dist * inv;
                        if (root.originEdge === "right")
                            return dist * inv;
                        return 0;
                    }
                    return 0;
                }
                y: {
                    if (root.controllerOnly || root.fadeOnly || root.originEdge === "center")
                        return 0;
                    const inv = 1 - root.visualProgress;
                    if (root.revealMode === "grow") {
                        if (root._isTopEdge)
                            return -root.slideDistance * inv;
                        if (root._isBottomEdge)
                            return root.slideDistance * inv;
                        return 0;
                    }
                    if (root.revealMode === "slide") {
                        const dist = root.height + M3Tokens.spacing.small;
                        if (root._isTopEdge)
                            return -dist * inv;
                        if (root._isBottomEdge)
                            return dist * inv;
                        return 0;
                    }
                    return 0;
                }
            },
            Rotation {
                origin.x: root._isLeftEdge ? 0 : root._isRightEdge ? contentHost.width : contentHost.width / 2
                origin.y: root._isTopEdge ? 0 : root._isBottomEdge ? contentHost.height : contentHost.height / 2
                axis.x: root._isHorizontalEdge ? 0 : (root._isBottomEdge ? 1 : -1)
                axis.y: root._isLeftEdge ? 1 : root._isRightEdge ? -1 : 0
                axis.z: 0
                angle: root.planeAngle
            }
        ]
    }
}
