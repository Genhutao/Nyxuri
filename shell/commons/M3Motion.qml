pragma Singleton
import QtQuick
import QtQuick.Window
import qs.commons

// Material 3 Expressive motion physics & dual-scheme token source.
// Exact spring (stiffness, dampingRatio) and web cubic-bezier fallback values
// trace verbatim to .agents/skills/m3-expressive/references/tokens.md
// (ExpressiveMotionTokens / StandardMotionTokens v0_14_0).
// Callers never name the scheme — swap Appearance.motionScheme globally.
// Pure QtObject so plain Qt6 qml probes load it identically to Quickshell.
QtObject {
    id: root

    // Speed tokens (note: `default` is a QML keyword, so use `normal` / `defaultSpeed`).
    readonly property int fast: 0
    readonly property int normal: 1
    readonly property int defaultSpeed: 1
    readonly property int slow: 2
    readonly property int loadingMorphInterval: 650
    readonly property int loadingRotationDuration: 4666
    // A single pass for long media titles on an otherwise idle surface.
    readonly property int marqueeHoldDuration: 1800
    readonly property int marqueeMsPerDp: 35

    readonly property string scheme: Appearance.motionScheme === "standard" ? "standard" : "expressive"
    readonly property bool isExpressive: root.scheme === "expressive"
    readonly property bool enabled: Appearance.animationsEnabled
    readonly property bool reducedMotion: Appearance.reducedMotion === true
    readonly property real speedScale: Math.max(0.25, Math.min(3.0, Appearance.motionSpeedScale))

    // Nyxuri Variant: secondary movements are independent of the M3 spring
    // scheme. Old themes without these axes get the quiet default. Disabling
    // motion always wins, including while a detail is still running.
    readonly property string detailMotion: "detailMotion" in Appearance
        && (Appearance.detailMotion === "off" || Appearance.detailMotion === "expressive")
        ? Appearance.detailMotion : "subtle"
    readonly property bool lowPower: "lowPower" in Appearance && Appearance.lowPower
    readonly property bool detailEnabled: root.enabled && !root.lowPower && !root.reducedMotion && root.detailMotion !== "off"
    readonly property real _intensity: !root.detailEnabled ? 0 : root.detailMotion === "expressive" ? 1 : 0.6
    readonly property real travelScale: root._intensity * root._axis("travelScale")
    readonly property bool travelEnabled: root.travelScale > 0
    readonly property real pressScale: root._intensity * root._axis("pressScale")
    readonly property real staggerScale: root._intensity * root._axis("staggerScale")
    readonly property real shakeScale: root._intensity * root._axis("shakeScale")
    readonly property real defocusScale: root._intensity * root._axis("defocusScale")

    // One bounded projection track per QML engine, independent of the
    // number of surfaces. The selected view survives motion reduction.
    // A reversal starts at the displayed value, with no repaint at idle.
    readonly property bool perspective: !("spatialView" in Appearance) || Appearance.spatialView !== "flat"
    readonly property real projection: Math.max(0, Math.min(1, root._projection))
    readonly property bool projecting: root._projectionMotion.running
    readonly property real spatialAmount: root.travelEnabled
        ? Math.min(1.5, root._axis("spatialDepth") * root.travelScale) * root.projection : 0
    // Nyxuri variant. Keep pointer relief independent from deliberate turns.
    readonly property real pointerAmount: root.spatialAmount > 0
        ? Math.min(1.5, root.spatialAmount * root._axis("pointerTilt")) : 0
    property real _projection: 0
    property bool _projectionReady: false
    readonly property NumberAnimation _projectionMotion: NumberAnimation {
        target: root
        property: "_projection"
        readonly property var spec: root.effectsSpec(root.slow)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: spec.bezierCurve
        onFinished: root._projection = root.perspective ? 1 : 0
    }
    function _project(instant) {
        if (!root._projectionReady)
            return;
        root._projectionMotion.stop();
        const target = root.perspective ? 1 : 0;
        const distance = Math.abs(root.projection - target);
        if (instant || !root.travelEnabled || distance < 0.0001) {
            root._projection = target;
            return;
        }
        root._projectionMotion.from = root.projection;
        root._projectionMotion.to = target;
        root._projectionMotion.duration = root.scaledDuration(root._projectionMotion.spec.duration * Math.sqrt(distance));
        root._projectionMotion.start();
    }
    Component.onCompleted: {
        root._projectionReady = true;
        root._project(true);
    }
    onPerspectiveChanged: root._project(false)
    onTravelEnabledChanged: if (!root.travelEnabled) root._project(true)

    // Retain touch geometry in the stationary owner. Apply this angle only
    // to the artwork or a transient reveal. Limit perspective displacement
    // on large surfaces as well as the maximum pitch of a small icon.
    // Pointer-only feedback can opt into pointerAmount. Route and window
    // changes continue to use the independent spatial depth preference.
    function planeAngle(span, progress, maximum, amount = root.spatialAmount) {
        if (!progress || !Number.isFinite(progress) || !(span > 0) || !Number.isFinite(span)
                || !(maximum > 0) || !Number.isFinite(maximum) || !(amount > 0) || !Number.isFinite(amount))
            return 0;
        const slope = Math.min(maximum, 12, 1650 / span);
        return Math.max(-slope, Math.min(slope, slope * Math.max(-1, Math.min(1, progress)) * amount));
    }

    function _axis(name) {
        const value = name in Appearance ? Appearance[name] : 1;
        return Number.isFinite(value) ? Math.max(0, Math.min(1.5, value)) : 1;
    }

    // Start with the first item. Even long lists and slow speed settings
    // never wait more than 120 ms before presenting the remaining items.
    function staggerDelay(index) {
        if (!Number.isFinite(index) || index < 1 || !root.staggerScale)
            return 0;
        return Math.min(120, Math.round(Math.floor(index) * 24 * root.staggerScale / root.speedScale));
    }

    function detailActiveFor(item) {
        return root.detailEnabled && root.activeFor(item);
    }

    // Explicit curves replace EffectsAnim's inherited cubic spline. Merely
    // assigning easing.type leaves the base bezierCurve binding in place.
    readonly property var linearClock: [0, 0, 1, 1, 1, 1]
    readonly property var smoothContact: [0.37, 0, 0.63, 1, 1, 1]

    // Smoothstep on either side of the crest gives the same pose and
    // velocity at the join. Reversals start at the rendered signed angle.
    function turnPose(t, start, target, crest = 0.4) {
        const rising = t <= crest;
        const u = rising ? t / crest : (t - crest) / (1 - crest);
        const amount = u * u * (3 - 2 * u);
        return rising ? start + (target - start) * amount : target * (1 - amount);
    }

    // Nyxuri variant. The same pose at the same reveal fraction, even when
    // a drawer changes direction. Both endpoints have zero slope. The
    // camera applies the user's intensity once, after gesture arbitration.
    function revealDepth(opacity, pull = 0) {
        const u = Number.isFinite(opacity) ? Math.max(0, Math.min(1, opacity)) : 0;
        const contact = Number.isFinite(pull) ? Math.max(0, Math.min(1, pull)) : 0;
        const lift = 4 * u * (1 - u);
        return Math.max(contact, lift * lift);
    }

    // Nyxuri Variant: step duration for slider/input boundary rejection shake.
    readonly property int shakeStepDuration: 45
    // Material 3 two-phase ripple timings (adapted from QmlMaterial ripple_motion.cpp).
    readonly property int rippleHoldDuration: 450
    readonly property int rippleReleaseDuration: 350
    readonly property int rippleFadeDelay: 120
    readonly property int rippleFadeDuration: 180

    // Expressive scheme (M3 recommended default: spatial bounces, effects never overshoot).
    readonly property QtObject expressive: QtObject {
        readonly property QtObject fastSpatial: QtObject {
            readonly property real dampingRatio: 0.6
            readonly property real stiffness: 800
            readonly property int duration: 350
            readonly property var bezierCurve: [0.42, 1.67, 0.21, 0.90, 1, 1]
        }
        readonly property QtObject defaultSpatial: QtObject {
            readonly property real dampingRatio: 0.8
            readonly property real stiffness: 380
            readonly property int duration: 500
            readonly property var bezierCurve: [0.38, 1.21, 0.22, 1.00, 1, 1]
        }
        readonly property QtObject slowSpatial: QtObject {
            readonly property real dampingRatio: 0.8
            readonly property real stiffness: 200
            readonly property int duration: 650
            readonly property var bezierCurve: [0.39, 1.29, 0.35, 0.98, 1, 1]
        }
        readonly property QtObject fastEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 3800
            readonly property int duration: 150
            readonly property var bezierCurve: [0.31, 0.94, 0.34, 1.00, 1, 1]
        }
        readonly property QtObject defaultEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 1600
            readonly property int duration: 200
            readonly property var bezierCurve: [0.34, 0.80, 0.34, 1.00, 1, 1]
        }
        readonly property QtObject slowEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 800
            readonly property int duration: 300
            readonly property var bezierCurve: [0.34, 0.88, 0.34, 1.00, 1, 1]
        }
    }

    // Standard scheme (utilitarian: minimal spatial bounce, identical effects).
    readonly property QtObject standard: QtObject {
        readonly property QtObject fastSpatial: QtObject {
            readonly property real dampingRatio: 0.9
            readonly property real stiffness: 1400
            readonly property int duration: 350
            readonly property var bezierCurve: [0.27, 1.06, 0.18, 1.00, 1, 1]
        }
        readonly property QtObject defaultSpatial: QtObject {
            readonly property real dampingRatio: 0.9
            readonly property real stiffness: 700
            readonly property int duration: 500
            readonly property var bezierCurve: [0.27, 1.06, 0.18, 1.00, 1, 1]
        }
        readonly property QtObject slowSpatial: QtObject {
            readonly property real dampingRatio: 0.9
            readonly property real stiffness: 300
            readonly property int duration: 750
            readonly property var bezierCurve: [0.27, 1.06, 0.18, 1.00, 1, 1]
        }
        readonly property QtObject fastEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 3800
            readonly property int duration: 150
            readonly property var bezierCurve: [0.31, 0.94, 0.34, 1.00, 1, 1]
        }
        readonly property QtObject defaultEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 1600
            readonly property int duration: 200
            readonly property var bezierCurve: [0.34, 0.80, 0.34, 1.00, 1, 1]
        }
        readonly property QtObject slowEffects: QtObject {
            readonly property real dampingRatio: 1.0
            readonly property real stiffness: 800
            readonly property int duration: 300
            readonly property var bezierCurve: [0.34, 0.88, 0.34, 1.00, 1, 1]
        }
    }

    function spatialSpec(speed, schemeOverride) {
        const useStandard = (schemeOverride === "standard")
            || (schemeOverride !== "expressive" && (root.reducedMotion || !root.isExpressive));
        const active = useStandard ? root.standard : root.expressive;
        if (speed === root.fast)
            return active.fastSpatial;
        if (speed === root.slow)
            return active.slowSpatial;
        return active.defaultSpatial;
    }

    function effectsSpec(speed, schemeOverride) {
        const active = (schemeOverride === "standard" || schemeOverride === "expressive")
            ? (schemeOverride === "standard" ? root.standard : root.expressive)
            : (root.isExpressive ? root.expressive : root.standard);
        if (speed === root.fast)
            return active.fastEffects;
        if (speed === root.slow)
            return active.slowEffects;
        return active.defaultEffects;
    }

    function scaledDuration(ms) {
        if (!root.enabled)
            return 0;
        return Math.max(1, Math.round(ms / root.speedScale));
    }

    // Window-visibility motion gate (inspired by QmlMaterial).
    // Prevents timers, rotations, and springs from running in hidden or minimized windows.
    function activeFor(item) {
        if (!root.enabled || !item || !item.visible)
            return false;
        const win = item.Window ? item.Window.window : null;
        return !win || (win.visible && win.visibility !== Window.Minimized);
    }

    // From M3 transitions.md §3 ("Exit the screen"): Emphasized accelerate, short4 (200ms).
    // Zero overshoot so dismissing popups/drawers retract crisply back to origin.
    readonly property QtObject exitSpatial: QtObject {
        readonly property real dampingRatio: 1.0
        readonly property real stiffness: 0
        readonly property int duration: 200
        readonly property var bezierCurve: [0.3, 0, 0.8, 0.15, 1, 1]
    }

    // Note: Qt6 SpringAnimation diverged (>1e25..1e80) under raw Compose
    // stiffness/damping units in the offscreen Qt6 probe, while the official
    // M3E cubic-bezier fallbacks hit exact analytical overshoots (1.090 /
    // 1.014 / 1.019 vs 1.095 / 1.015 / 1.015) and stay 100% compatible with
    // qs-rs. M3SpatialAnim therefore defaults to Easing.BezierSpline while
    // retaining exact (stiffness, dampingRatio) tokens here for future
    // analytical spring samplers.
}
