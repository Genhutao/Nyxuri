import QtQuick
import qs.commons
import qs.ui

// Material 3 Expressive canonical Slider (XS–XL, Standard/Centered,
// Horizontal/Vertical, discrete stop indicators, 6dp handle gap, 4->2dp handle morph,
// adaptive value indicator pill positioned clear of thumb, smooth jump/step motion,
// and inset icon for M/L/XL). Pure QtQuick — zero Qt5Compat / QtQuick.Controls.
Item {
    id: root

    property real from: 0.0
    property real to: 1.0
    property real value: 0.5
    property real stepSize: 0.0
    property string size: "xs"            // "xs" | "s" | "m" | "l" | "xl"
    property string variant: "standard"   // "standard" | "centered"
    property int orientation: Qt.Horizontal
    property bool showStops: true
    property bool showValueIndicator: true
    property var valueFormatter: null
    property string insetIcon: ""
    property bool wheelEnabled: false
    property bool autoUpdateValue: true
    property bool forcePressed: false
    property string accessibleName: ""
    property color activeColorOverride: "transparent"
    property color activeOnColorOverride: "transparent"
    property real markerRatio: -1.0
    property bool showMarker: true
    property real outerCornerOverride: -1
    property bool locked: false

    readonly property bool isHorizontal: root.orientation === Qt.Horizontal
    readonly property bool isCentered: root.variant === "centered"
    readonly property bool pressed: root.enabled && (mouseArea.pressed || root.forcePressed)
    readonly property bool hovered: root.enabled && mouseArea.containsMouse
    readonly property bool _animate: root._ready && root.enabled && M3Motion.detailActiveFor(root)
    readonly property bool _travel: root._animate && M3Motion.travelScale > 0

    readonly property var _spec: {
        switch (root.size) {
        case "s":
            return { track: 24, handleLen: 44, outerRad: M3Tokens.shape.small, insetIcon: 0 };
        case "m":
            return { track: 40, handleLen: 52, outerRad: M3Tokens.shape.medium, insetIcon: 24 };
        case "l":
            return { track: 56, handleLen: 68, outerRad: M3Tokens.shape.large, insetIcon: 24 };
        case "xl":
            return { track: 96, handleLen: 108, outerRad: M3Tokens.shape.extraLarge, insetIcon: 32 };
        default: // "xs"
            return { track: 16, handleLen: 44, outerRad: M3Tokens.shape.small, insetIcon: 0 };
        }
    }

    readonly property int trackThickness: M3Tokens.dp(root._spec.track)
    readonly property int handleLength: M3Tokens.dp(root._spec.handleLen)
    readonly property int handleThickness: M3Tokens.dp((root.pressed || root.activeFocus) ? 2 : 4)
    readonly property int handleGap: M3Tokens.dp(6)
    readonly property int innerCorner: M3Tokens.dp(2)
    readonly property int outerCorner: root.outerCornerOverride >= 0 ? root.outerCornerOverride : root._spec.outerRad
    readonly property int stopSize: M3Tokens.dp(4)
    readonly property int stopInset: M3Tokens.dp(6)
    readonly property int insetIconSize: M3Tokens.dp(root._spec.insetIcon)
    readonly property bool canShowInsetIcon: !root.isCentered && root.insetIcon.length > 0 && root._spec.insetIcon > 0

    readonly property real rangeSpan: Math.max(0.0001, root.to - root.from)
    readonly property real _step: root.stepSize > 0 ? root.stepSize : root.rangeSpan / 20
    readonly property real effectiveValue: root._dragging ? root._dragValue : root.value
    readonly property real clampedValue: Math.max(root.from, Math.min(root.to, root.effectiveValue))
    readonly property real normalizedValue: (root.clampedValue - root.from) / root.rangeSpan

    // Animated visual value: smooth on track click-jump / keyboard step, instant while dragging.
    property real _visualNormalized: root.normalizedValue
    readonly property real displayNormalized: root._dragging || !root._travel
        ? root.normalizedValue : Math.max(0, Math.min(1, root._visualNormalized))

    readonly property real trackLength: Math.max(root.handleLength, root.isHorizontal ? root.width : root.height)
    readonly property real _edgeInset: M3Tokens.dp(2)
    readonly property real _usableLength: Math.max(1, root.trackLength - root._edgeInset * 2)
    readonly property real handlePos: root.isHorizontal
        ? (root._edgeInset + root.displayNormalized * root._usableLength)
        : (root.trackLength - root._edgeInset - root.displayNormalized * root._usableLength)
    readonly property real centerPos: root.trackLength / 2

    // Keep the 6dp break constant even while the handle itself is morphing.
    readonly property real _gapHalf: (root.isHorizontal ? handle.width : handle.height) / 2 + root.handleGap

    // Active / Inactive segment geometry (1D along main axis)
    readonly property real _stdActiveLen: root.isHorizontal
        ? Math.max(0, root.handlePos - root._gapHalf)
        : Math.max(0, root.trackLength - (root.handlePos + root._gapHalf))
    readonly property real _stdInactiveStart: root.isHorizontal
        ? (root.handlePos + root._gapHalf)
        : 0
    readonly property real _stdInactiveLen: root.isHorizontal
        ? Math.max(0, root.trackLength - root._stdInactiveStart)
        : Math.max(0, root.handlePos - root._gapHalf)

    readonly property color _activeColor: root.enabled
        ? (root.activeColorOverride.a > 0 ? root.activeColorOverride : M3Tokens.color.m3primary)
        : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent)
    readonly property color _inactiveColor: root.enabled
        ? M3Tokens.color.m3secondaryContainer
        : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContainer)
    readonly property color _activeStopColor: root.enabled
        ? (root.activeOnColorOverride.a > 0 ? root.activeOnColorOverride : M3Tokens.color.m3onPrimary)
        : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent)
    readonly property color _inactiveStopColor: root.enabled
        ? M3Tokens.color.m3onSecondaryContainer
        : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent)

    readonly property int discreteStopCount: {
        if (root.stepSize <= 0)
            return 0;
        // The last interval may be shorter (e.g. 0, 3, 6, 9, 10).
        const steps = Math.ceil(root.rangeSpan / root.stepSize - 1e-9);
        return (steps >= 1 && steps <= 24) ? steps + 1 : 0;
    }

    readonly property string formattedValue: {
        if (typeof root.valueFormatter === "function")
            return String(root.valueFormatter(root.clampedValue));
        if (root.stepSize >= 1)
            return String(Math.round(root.clampedValue));
        return Math.round(root.normalizedValue * 100) + "%";
    }

    property bool _ready: false
    property bool _dragging: false
    property real _dragValue: 0
    property real _wheelRemainder: 0
    property bool _pixelWheel: false

    signal moved(real value)
    signal committed(real value)
    signal lockedInteraction()
    signal resetRequested()

    onLockedChanged: root._cancelInput()
    onEnabledChanged: if (!root.enabled) root._cancelInput()
    onVisibleChanged: if (!root.visible) root._cancelInput()
    onHoveredChanged: if (!root.hovered) root._wheelRemainder = 0
    onWheelEnabledChanged: root._wheelRemainder = 0
    onActiveFocusChanged: root._wheelRemainder = 0

    function _cancelInput() {
        root._dragging = false;
        root._wheelRemainder = 0;
    }

    Behavior on _visualNormalized {
        enabled: root._travel && !root._dragging
        SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }

    function _snapValue(raw) {
        let clamped = Math.max(root.from, Math.min(root.to, raw));
        if (clamped === root.from || clamped === root.to)
            return clamped;
        if (root.stepSize > 0) {
            const idx = Math.round((clamped - root.from) / root.stepSize);
            const snapped = root.from + idx * root.stepSize;
            if (root.to - clamped <= Math.abs(snapped - clamped))
                return root.to;
            clamped = Math.max(root.from, Math.min(root.to, snapped));
        }
        return clamped;
    }

    function _setFromPointer(px, py) {
        const ratio = root.isHorizontal
            ? (px - root._edgeInset) / root._usableLength
            : 1.0 - (py - root._edgeInset) / root._usableLength;
        const next = root._snapValue(root.from + Math.max(0, Math.min(1, ratio)) * root.rangeSpan);
        const changed = next !== root.effectiveValue;
        if (root._dragging)
            root._dragValue = next;
        if (changed) {
            if (root.autoUpdateValue)
                root.value = next;
            root.moved(next);
        }
    }

    function _stepBy(delta) {
        let origin = root.clampedValue;
        // Start at the next valid stop even after End, or when an external
        // binding initially supplied a value between stops.
        if (root.stepSize > 0) {
            const index = (origin - root.from) / root.stepSize;
            origin = root.from + (delta < 0 ? Math.ceil(index - 1e-9) : Math.floor(index + 1e-9)) * root.stepSize;
        }
        root._moveTo(origin + delta);
    }

    function _moveTo(value) {
        if (!root.enabled || root._dragging)
            return;
        if (root.locked) {
            root.lockedInteraction();
            return;
        }
        const next = root._snapValue(value);
        if (next !== root.clampedValue) {
            if (root.autoUpdateValue)
                root.value = next;
            root.moved(next);
            root.committed(next);
        }
    }

    function _overlapsInset(pos) {
        if (!insetIconItem.visible)
            return false;
        const start = root.isHorizontal ? insetIconItem.x : insetIconItem.y;
        const span = root.isHorizontal ? insetIconItem.width : insetIconItem.height;
        const gap = M3Tokens.dp(4);
        return pos >= start - gap && pos <= start + span + gap;
    }

    // Same units as WheelScrollController: one detent is 120 angle units
    // or 40 pixels. A precision wheel can split one detent into many events.
    // Let unfocused touchpad gestures and outward input scroll the parent.
    function _handleWheel(event) {
        event.accepted = false;
        const pixel = event.pixelDelta.x !== 0 || event.pixelDelta.y !== 0;
        const amount = pixel ? event.pixelDelta.y * 3 : event.angleDelta.y;
        if (!root.wheelEnabled || !root.enabled || event.modifiers !== Qt.NoModifier
                || !amount || !Number.isFinite(amount) || (pixel && !root.activeFocus)
                || (!root.locked && (amount > 0 ? root.clampedValue >= root.to : root.clampedValue <= root.from))) {
            root._wheelRemainder = 0;
            return;
        }
        event.accepted = true;
        if (root._dragging)
            return;
        if (root._pixelWheel !== pixel || root._wheelRemainder * amount < 0)
            root._wheelRemainder = 0;
        root._pixelWheel = pixel;
        root._wheelRemainder += amount;
        const steps = Math.trunc(root._wheelRemainder / 120);
        if (steps) {
            root._wheelRemainder -= steps * 120;
            root._stepBy(steps * root._step);
        }
    }

    implicitWidth: root.isHorizontal ? M3Tokens.dp(220) : Math.max(root.handleLength, M3Tokens.size.touchTarget)
    implicitHeight: root.isHorizontal ? Math.max(root.handleLength, M3Tokens.size.touchTarget) : M3Tokens.dp(220)
    focus: false
    activeFocusOnTab: root.enabled

    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName
    Accessible.focusable: root.enabled
    Accessible.description: root.formattedValue
    Accessible.readOnly: root.locked
    Accessible.onIncreaseAction: root._stepBy(root._step)
    Accessible.onDecreaseAction: root._stepBy(-root._step)

    function _enableAnimations() {
        root._ready = true;
    }
    Component.onCompleted: Qt.callLater(root._enableAnimations)

    Keys.onLeftPressed: event => {
        event.accepted = true;
        root._stepBy(-root._step);
    }
    Keys.onRightPressed: event => {
        event.accepted = true;
        root._stepBy(root._step);
    }
    Keys.onDownPressed: event => {
        event.accepted = true;
        root._stepBy(-root._step);
    }
    Keys.onUpPressed: event => {
        event.accepted = true;
        root._stepBy(root._step);
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Home) {
            event.accepted = true;
            root._moveTo(root.from);
        } else if (event.key === Qt.Key_End) {
            event.accepted = true;
            root._moveTo(root.to);
        } else if (event.key === Qt.Key_PageUp) {
            event.accepted = true;
            root._stepBy(root.stepSize > 0 ? root.stepSize * 2 : root.rangeSpan / 10);
        } else if (event.key === Qt.Key_PageDown) {
            event.accepted = true;
            root._stepBy(-(root.stepSize > 0 ? root.stepSize * 2 : root.rangeSpan / 10));
        }
    }

    // Track container (centered perpendicular to main axis)
    Item {
        id: trackHost

        x: root.isHorizontal ? 0 : (root.width - root.trackThickness) / 2
        y: root.isHorizontal ? (root.height - root.trackThickness) / 2 : 0
        width: root.isHorizontal ? root.width : root.trackThickness
        height: root.isHorizontal ? root.trackThickness : root.height

        // --- Standard variant tracks ---
        Rectangle {
            id: stdActiveTrack

            visible: !root.isCentered && (root.isHorizontal ? width > 0.5 : height > 0.5)
            color: root._activeColor
            x: 0
            y: root.isHorizontal ? 0 : (root.trackLength - root._stdActiveLen)
            width: root.isHorizontal ? root._stdActiveLen : root.trackThickness
            height: root.isHorizontal ? root.trackThickness : root._stdActiveLen
            topLeftRadius: M3Tokens.resolvedRadius(root.isHorizontal ? root.outerCorner : root.innerCorner, width, height)
            topRightRadius: M3Tokens.resolvedRadius(root.innerCorner, width, height)
            bottomLeftRadius: M3Tokens.resolvedRadius(root.outerCorner, width, height)
            bottomRightRadius: M3Tokens.resolvedRadius(root.isHorizontal ? root.innerCorner : root.outerCorner, width, height)

            Behavior on color {
                enabled: root._ready && M3Motion.activeFor(root)
                ColorAnim {
                    speed: M3Motion.fast
                }
            }
        }

        Rectangle {
            id: stdInactiveTrack

            visible: !root.isCentered && (root.isHorizontal ? width > 0.5 : height > 0.5)
            color: root._inactiveColor
            x: root.isHorizontal ? root._stdInactiveStart : 0
            y: 0
            width: root.isHorizontal ? root._stdInactiveLen : root.trackThickness
            height: root.isHorizontal ? root.trackThickness : root._stdInactiveLen
            topLeftRadius: M3Tokens.resolvedRadius(root.isHorizontal ? root.innerCorner : root.outerCorner, width, height)
            topRightRadius: M3Tokens.resolvedRadius(root.outerCorner, width, height)
            bottomLeftRadius: M3Tokens.resolvedRadius(root.innerCorner, width, height)
            bottomRightRadius: M3Tokens.resolvedRadius(root.isHorizontal ? root.outerCorner : root.innerCorner, width, height)
        }

        // --- Centered variant tracks (loaded only when variant === "centered") ---
        Loader {
            anchors.fill: parent
            active: root.isCentered
            sourceComponent: centeredTracksComp
        }

        Component {
            id: centeredTracksComp

            Item {
                anchors.fill: parent

                Rectangle {
                    id: ctrInactiveStart

                    readonly property real endPos: root.handlePos <= root.centerPos
                        ? Math.max(0, root.handlePos - root._gapHalf)
                        : root.centerPos
                    readonly property bool touchesHandle: root.handlePos <= root.centerPos

                    visible: endPos > 0.5
                    color: root._inactiveColor
                    x: 0
                    y: 0
                    width: root.isHorizontal ? endPos : root.trackThickness
                    height: root.isHorizontal ? root.trackThickness : endPos
                    topLeftRadius: M3Tokens.resolvedRadius(root.outerCorner, width, height)
                    topRightRadius: M3Tokens.resolvedRadius(root.isHorizontal ? (touchesHandle ? root.innerCorner : 0) : root.outerCorner, width, height)
                    bottomLeftRadius: M3Tokens.resolvedRadius(root.isHorizontal ? root.outerCorner : (touchesHandle ? root.innerCorner : 0), width, height)
                    bottomRightRadius: M3Tokens.resolvedRadius(touchesHandle ? root.innerCorner : 0, width, height)
                }

                Rectangle {
                    id: ctrInactiveEnd

                    readonly property real startPos: root.handlePos >= root.centerPos
                        ? Math.min(root.trackLength, root.handlePos + root._gapHalf)
                        : root.centerPos
                    readonly property real segLen: Math.max(0, root.trackLength - startPos)
                    readonly property bool touchesHandle: root.handlePos >= root.centerPos

                    visible: segLen > 0.5
                    color: root._inactiveColor
                    x: root.isHorizontal ? startPos : 0
                    y: root.isHorizontal ? 0 : startPos
                    width: root.isHorizontal ? segLen : root.trackThickness
                    height: root.isHorizontal ? root.trackThickness : segLen
                    topLeftRadius: M3Tokens.resolvedRadius(touchesHandle ? root.innerCorner : 0, width, height)
                    topRightRadius: M3Tokens.resolvedRadius(root.isHorizontal ? root.outerCorner : (touchesHandle ? root.innerCorner : 0), width, height)
                    bottomLeftRadius: M3Tokens.resolvedRadius(root.isHorizontal ? (touchesHandle ? root.innerCorner : 0) : root.outerCorner, width, height)
                    bottomRightRadius: M3Tokens.resolvedRadius(root.outerCorner, width, height)
                }

                Rectangle {
                    id: ctrActiveBar

                    readonly property bool atStart: root.handlePos < root.centerPos
                    readonly property real aStart: atStart
                        ? Math.min(root.centerPos, root.handlePos + root._gapHalf)
                        : root.centerPos
                    readonly property real aEnd: atStart
                        ? root.centerPos
                        : Math.max(root.centerPos, root.handlePos - root._gapHalf)
                    readonly property real segLen: Math.max(0, aEnd - aStart)

                    visible: segLen > 0.5
                    color: root._activeColor
                    x: root.isHorizontal ? aStart : 0
                    y: root.isHorizontal ? 0 : aStart
                    width: root.isHorizontal ? segLen : root.trackThickness
                    height: root.isHorizontal ? root.trackThickness : segLen
                    topLeftRadius: M3Tokens.resolvedRadius(atStart ? root.innerCorner : 0, width, height)
                    topRightRadius: M3Tokens.resolvedRadius(root.isHorizontal ? (atStart ? 0 : root.innerCorner) : (atStart ? root.innerCorner : 0), width, height)
                    bottomLeftRadius: M3Tokens.resolvedRadius(root.isHorizontal ? (atStart ? root.innerCorner : 0) : (atStart ? 0 : root.innerCorner), width, height)
                    bottomRightRadius: M3Tokens.resolvedRadius(atStart ? 0 : root.innerCorner, width, height)
                }
            }
        }

        // --- Stop indicators (discrete ticks or continuous end dot) ---
        Repeater {
            model: root.showStops ? (root.discreteStopCount > 0 ? root.discreteStopCount : (root.isCentered ? 2 : 1)) : 0

            delegate: Rectangle {
                required property int index

                readonly property real stopRatio: root.discreteStopCount > 0
                    ? Math.min(1, index * root.stepSize / root.rangeSpan)
                    : (root.isCentered ? (index === 0 ? 0.0 : 1.0) : 1.0)
                readonly property real posAlong: root.isHorizontal
                    ? (root.stopInset + stopRatio * (root.trackLength - root.stopInset * 2))
                    : (root.trackLength - root.stopInset - stopRatio * (root.trackLength - root.stopInset * 2))
                readonly property bool isActiveSide: root.isCentered
                    ? (Math.abs(stopRatio - 0.5) <= Math.abs(root.displayNormalized - 0.5) && (stopRatio - 0.5) * (root.displayNormalized - 0.5) >= 0)
                    : (stopRatio <= root.displayNormalized)
                readonly property bool nearHandle: Math.abs(posAlong - root.handlePos) < (root._gapHalf + root.stopSize)

                readonly property bool crowdedEnd: root.discreteStopCount > 0 && index === root.discreteStopCount - 2
                    && (1 - stopRatio) * (root.trackLength - root.stopInset * 2) < root.stopSize * 2

                visible: !nearHandle && !crowdedEnd && !root._overlapsInset(posAlong)
                width: root.stopSize
                height: root.stopSize
                radius: root.stopSize / 2
                color: isActiveSide ? root._activeStopColor : root._inactiveStopColor
                x: root.isHorizontal ? (posAlong - width / 2) : (root.trackThickness - width) / 2
                y: root.isHorizontal ? (root.trackThickness - height) / 2 : (posAlong - height / 2)
            }
        }

        // --- Marker notch (subtle 2dp pill, e.g. nominal 100% mark) ---
        Rectangle {
            id: markerDot

            readonly property real posAlong: root.isHorizontal
                ? (root.stopInset + root.markerRatio * (root.trackLength - root.stopInset * 2))
                : (root.trackLength - root.stopInset - root.markerRatio * (root.trackLength - root.stopInset * 2))
            readonly property bool nearHandle: Math.abs(posAlong - root.handlePos) < (root._gapHalf + M3Tokens.dp(4))

            visible: root.showMarker && root.markerRatio > 0.02 && root.markerRatio < 0.98 && !nearHandle && !root._overlapsInset(posAlong)
            width: root.isHorizontal ? M3Tokens.dp(2) : Math.min(root.trackThickness * 0.36, M3Tokens.dp(14))
            height: root.isHorizontal ? Math.min(root.trackThickness * 0.36, M3Tokens.dp(14)) : M3Tokens.dp(2)
            radius: Math.min(width, height) / 2
            opacity: 0.45
            color: root.displayNormalized >= root.markerRatio ? root._activeStopColor : root._inactiveStopColor
            x: root.isHorizontal ? (posAlong - width / 2) : (root.trackThickness - width) / 2
            y: root.isHorizontal ? (root.trackThickness - height) / 2 : (posAlong - height / 2)
        }

        // --- Inset icon (standard M/L/XL only; flips side if active segment too narrow) ---
        MaterialSymbol {
            id: insetIconItem

            readonly property bool fitsInActive: root._stdActiveLen >= (root.insetIconSize + M3Tokens.dp(16))
            readonly property real pad: M3Tokens.dp(10)

            visible: root.canShowInsetIcon && (fitsInActive || root._stdInactiveLen >= root.insetIconSize + M3Tokens.dp(16))
            text: root.insetIcon
            iconSize: root.insetIconSize
            color: fitsInActive
                ? (root.activeOnColorOverride.a > 0 ? root.activeOnColorOverride : M3Tokens.color.m3onPrimary)
                : M3Tokens.color.m3onSecondaryContainer
            fill: 1
            x: root.isHorizontal
                ? (fitsInActive ? pad : Math.min(root.trackLength - pad - width, root._stdInactiveStart + pad))
                : (root.trackThickness - width) / 2
            y: root.isHorizontal
                ? (root.trackThickness - height) / 2
                : (fitsInActive ? (root.trackLength - pad - height) : Math.max(pad, root.handlePos - root._gapHalf - pad - height))

            Behavior on color {
                enabled: root._ready && M3Motion.activeFor(root)
                ColorAnim {
                    speed: M3Motion.fast
                }
            }
        }
    }

    // --- Vertical / perpendicular bar handle (4dp -> 2dp on press/focus) ---
    Surface {
        id: handle

        property real thickness: root.handleThickness
        readonly property real stroke: root._animate && M3Motion.pressScale > 0 ? handle.thickness : root.handleThickness
        width: root.isHorizontal ? handle.stroke : root.handleLength
        height: root.isHorizontal ? root.handleLength : handle.stroke
        x: root.isHorizontal ? (root.handlePos - width / 2) : (root.width - width) / 2
        y: root.isHorizontal ? (root.height - height) / 2 : (root.handlePos - height / 2)
        radius: Math.min(width, height) / 2
        animateRadius: false
        animateColor: root._animate
        colorAnimSpeed: M3Motion.fast
        surfaceColor: root._activeColor

        Behavior on thickness {
            enabled: root._animate && M3Motion.pressScale > 0
            SpatialAnim {
                schemeOverride: "standard"
                speed: M3Motion.fast
            }
        }

        FocusIndicator {
            active: root.activeFocus && root.enabled
            radius: handle.radius
        }
    }

    // --- Value indicator pill (loaded only on press/drag/focus; adaptive width & side-anchored when vertical) ---
    Loader {
        id: valuePillLoader

        z: 10
        readonly property bool wanted: root.showValueIndicator && root.enabled && root.visible && (root.pressed || root.activeFocus)
        property bool retained: false
        active: wanted || (root._animate && retained)
        onLoaded: retained = true
        onActiveChanged: if (!active) retained = false
        onWantedChanged: if (!wanted && !item?.opacity) retained = false
        sourceComponent: valuePillComp
    }

    Component {
        id: valuePillComp

        Rectangle {
            id: pill
            readonly property real pillGap: M3Tokens.dp(12)
            readonly property real sideX: handle.x - pillGap - width
            property real lift: 0
            property bool ready: false

            opacity: pill.ready && valuePillLoader.wanted ? 1 : 0
            onOpacityChanged: if (!opacity && !valuePillLoader.wanted) valuePillLoader.retained = false
            Behavior on opacity {
                enabled: root._animate
                EffectsAnim { speed: M3Motion.fast }
            }
            width: Math.max(M3Tokens.dp(48), pillLabel.implicitWidth + M3Tokens.dp(24))
            height: M3Tokens.dp(44)
            radius: height / 2
            color: M3Tokens.color.m3inverseSurface
            x: root.isHorizontal
                ? Math.max(0, Math.min(root.width - width, root.handlePos - width / 2))
                : (sideX >= -M3Tokens.dp(4) ? sideX : (handle.x + handle.width + pillGap))
            y: root.isHorizontal
                ? (handle.y - pillGap - height)
                : Math.max(0, Math.min(root.height - height, root.handlePos - height / 2))

            // Each visible pill owns one entry spring. Enter perpendicular
            // to the track without adding lag to direct manipulation.
            transform: Translate {
                x: !root.isHorizontal && root._travel ? (pill.sideX >= -M3Tokens.dp(4) ? pill.lift : -pill.lift) : 0
                y: root.isHorizontal && root._travel ? pill.lift : 0
            }

            SpatialAnim {
                id: enter
                target: pill
                property: "lift"
                from: Math.min(pill.pillGap / 2, M3Tokens.dp(4) * M3Motion.travelScale)
                to: 0
                speed: M3Motion.fast
            }
            Component.onCompleted: {
                pill.ready = true;
                if (root._travel)
                    enter.start();
            }

            Label {
                id: pillLabel
                anchors.centerIn: parent
                role: "labelLarge"
                text: root.formattedValue
                color: M3Tokens.color.m3inverseOnSurface
                maximumLineCount: 1
            }
        }
    }

    MouseArea {
        id: mouseArea

        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: !root.enabled
            ? Qt.ArrowCursor
            : (root.locked ? Qt.ForbiddenCursor : (root._dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor))

        onPressed: mouse => {
            root._wheelRemainder = 0;
            if (root.activeFocusOnTab)
                root.forceActiveFocus(Qt.MouseFocusReason);
            if (root.locked) {
                root.lockedInteraction();
                return;
            }
            if (mouse.button === Qt.RightButton) {
                root.resetRequested();
                return;
            }
            root._dragValue = root.clampedValue;
            root._dragging = true;
            root._setFromPointer(mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
            if (root._dragging && !root.locked && pressed)
                root._setFromPointer(mouse.x, mouse.y);
        }
        onReleased: mouse => {
            if (!root._dragging || root.locked)
                return;
            root._setFromPointer(mouse.x, mouse.y);
            const finalValue = root.clampedValue;
            root._dragging = false;
            root.committed(finalValue);
        }
        onCanceled: {
            root._dragging = false;
        }
        onWheel: wheel => root._handleWheel(wheel)
    }
}
