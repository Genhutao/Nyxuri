pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

// All controls inside the scene are samples. They never change the radios,
// audio or brightness of the user's machine.
Item {
    id: root

    property int layerIndex: 0
    property int sculptureKind: 0
    property bool adjustingDepth: false
    property real yaw: 26
    property real pitch: 23
    property real spin: 0
    property real zoom: 1
    property real opening: 1
    property int chosenApp: 2
    property bool previewWifi: true
    property bool previewBluetooth: false
    property real lightLevel: 0.76
    property real soundLevel: 0.47
    property bool pointerFocus: false
    readonly property bool perspective: M3Motion.perspective
    readonly property bool running: openingAnim.running
    readonly property bool transitioning: cameraMotion.running || (root.canTravel && M3Motion.projecting)
    readonly property bool canTravel: M3Motion.travelEnabled && M3Motion.detailActiveFor(root)
    readonly property bool sampling: root.layerIndex === 4
    readonly property bool canAnimate: !root.sampling && root.perspective && root.canTravel
    readonly property bool canOrbit: !root.sampling && root.perspective && root.visible
    readonly property real projection: root.canTravel ? M3Motion.projection : root.perspective ? 1 : 0
    readonly property string hint: {
        switch (root.layerIndex) {
        case 1:
            return root.perspective ? I18n.tr("Drag to rotate · Click to change shape") : I18n.tr("Click to change shape");
        case 2:
            return I18n.tr("Try the switches and sliders · Preview only");
        case 3:
            return I18n.tr("Select an icon · Preview only");
        case 4:
            if (sample.item?.showSymbol)
                return sample.item.canLift ? I18n.tr("Tap to lift · Drag to turn") : I18n.tr("Click to change shape");
            return sample.item?.canLift ? I18n.tr("Tap to lift · Swipe to dismiss") : I18n.tr("Try the card · Preview only");
        default:
            return root.perspective ? I18n.tr("Drag to rotate · Click a layer") : I18n.tr("Click a layer to inspect it");
        }
    }

    signal expandRequested()

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: I18n.tr("Desktop preview")
    Accessible.description: root.hint + " · " + I18n.tr("Arrow keys rotate · Home resets the view")
        + " · " + I18n.tr("1–5 select a layer · Space interacts")
        + (root.layerIndex === 2 ? " · " + I18n.tr("Space toggles Wi-Fi · Shift+Space toggles Bluetooth · B or V adjusts brightness or volume · Shift decreases") : "")
    Accessible.onPressAction: root.advance()

    function resetView() {
        root.finish();
        camera.settle();
        root.yaw = 26;
        root.pitch = 23;
        root.spin = 0;
        root.zoom = 1;
    }

    function select(index) {
        root.finish();
        root.layerIndex = Math.max(0, Math.min(4, index));
        root.zoom = 1;
    }

    // The frame also accepts these while its mode or layer selector is
    // focused. Leave space and arrow keys to the focused control.
    function handleShortcut(event) {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return false;
        const k = event.key;
        if (k !== Qt.Key_F && (k < Qt.Key_1 || k > Qt.Key_5))
            return false;
        event.accepted = true;
        if (!event.isAutoRepeat) {
            if (k === Qt.Key_F) {
                root.expandRequested();
            } else {
                root.forceActiveFocus(Qt.ShortcutFocusReason);
                root.select(k - Qt.Key_1);
            }
        }
        return true;
    }

    function finish() {
        openingAnim.stop();
        root.opening = 1;
    }

    function play() {
        if (!root.canAnimate)
            return;
        root.finish();
        camera.settle();
        openingAnim.restart();
    }

    function advance() {
        switch (root.layerIndex) {
        case 1:
            root.sculptureKind = (root.sculptureKind + 1) % 3;
            break;
        case 2:
            root.previewWifi = !root.previewWifi;
            break;
        case 3:
            root.chosenApp = (root.chosenApp + 1) % 6;
            break;
        case 4:
            if (sample.item)
                sample.item.activate();
            break;
        default:
            root.select(1);
        }
    }

    function turn(dx, dy, x0, y0, spin0) {
        if (!root.canOrbit)
            return;
        if (root.layerIndex === 1)
            root.spin = (spin0 + dx) % 360;
        else
            root.yaw = Math.max(-54, Math.min(54, x0 + dx));
        root.pitch = Math.max(-42, Math.min(54, y0 - dy));
    }

    function activate(id, x, y) {
        if (id === 10)
            root.previewWifi = !root.previewWifi;
        else if (id === 11)
            root.previewBluetooth = !root.previewBluetooth;
        else if (id === 12 || id === 13)
            root.adjust(id, x, y);
        else if (id >= 20 && id <= 25)
            root.chosenApp = id - 20;
        else if (root.layerIndex === 1 && id === 1)
            root.advance();
        else if (id !== root.layerIndex)
            root.select(id);
    }

    function adjust(id, x, y) {
        const amount = scene.levelAt(id, x, y);
        if (amount < 0)
            return;
        if (id === 12)
            root.lightLevel = amount;
        else
            root.soundLevel = amount;
    }

    // Layer focus is local. The projection track is shared with the desktop,
    // so opening this view halfway through a switch preserves its depth.
    QtObject {
        id: camera
        property bool ready: false
        property var start: [0, 0, 0]
        property var goal: [0, 0, 0]
        property real progress: 1

        function value(index) {
            return start[index] + (goal[index] - start[index]) * progress;
        }

        function settle() {
            cameraMotion.stop();
            progress = 1;
        }

        function move() {
            if (!ready)
                return;
            const next = [root.layerIndex === 1 ? 1 : 0, root.layerIndex === 2 ? 1 : 0,
                root.layerIndex === 3 ? 1 : 0];
            const here = [value(0), value(1), value(2)];
            cameraMotion.stop();
            start = here;
            goal = next;
            if (root.sampling || !root.canTravel || next.every((n, i) => n === here[i])) {
                progress = 1;
                return;
            }
            progress = 0;
            cameraMotion.start();
        }
    }

    M3.EffectsAnim {
        id: cameraMotion
        target: camera
        property: "progress"
        speed: M3Motion.slow
        from: 0
        to: 1
    }

    Component.onCompleted: {
        camera.ready = true;
        camera.move();
        camera.settle();
    }
    onLayerIndexChanged: camera.move()
    onPerspectiveChanged: {
        if (root.running)
            root.finish();
    }
    onCanTravelChanged: {
        if (!root.canTravel && camera.ready) {
            root.finish();
            camera.settle();
        }
    }
    onActiveFocusChanged: if (!activeFocus) pointerFocus = false
    Keys.onPressed: event => {
        const step = event.modifiers & Qt.ShiftModifier ? 15 : 5;
        const k = event.key;
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return;
        root.pointerFocus = false;
        if (root.handleShortcut(event))
            return;
        if (k === Qt.Key_Home) {
            root.resetView();
        } else if (root.layerIndex === 2 && k === Qt.Key_Space && event.modifiers & Qt.ShiftModifier) {
            root.previewBluetooth = !root.previewBluetooth;
        } else if (root.layerIndex === 2 && (k === Qt.Key_B || k === Qt.Key_V)) {
            const change = event.modifiers & Qt.ShiftModifier ? -0.05 : 0.05;
            if (k === Qt.Key_B)
                root.lightLevel = Math.max(0, Math.min(1, root.lightLevel + change));
            else
                root.soundLevel = Math.max(0, Math.min(1, root.soundLevel + change));
        } else if (k === Qt.Key_Space || k === Qt.Key_Return || k === Qt.Key_Enter) {
            if (!event.isAutoRepeat)
                root.advance();
        } else if (!root.sampling && (k === Qt.Key_Minus || k === Qt.Key_Plus || k === Qt.Key_Equal)) {
            root.zoom = Math.max(0.65, Math.min(1.6, root.zoom + (k === Qt.Key_Minus ? -0.1 : 0.1)));
        } else if (root.canOrbit && (k === Qt.Key_Left || k === Qt.Key_Right || k === Qt.Key_Up || k === Qt.Key_Down)) {
            root.turn(k === Qt.Key_Left ? -step : k === Qt.Key_Right ? step : 0,
                k === Qt.Key_Up ? -step : k === Qt.Key_Down ? step : 0, root.yaw, root.pitch, root.spin);
        } else {
            return;
        }
        event.accepted = true;
    }

    M3.SpatialAnim {
        id: openingAnim
        target: root
        property: "opening"
        speed: M3Motion.slow
        from: Math.max(0, 1 - M3Motion.travelScale)
        to: 1
    }

    SpatialCanvas {
        id: scene

        anchors.fill: parent
        visible: !root.sampling
        interactive: (input.pressed && input.moved) || root.adjustingDepth || root.running || root.transitioning
        yaw: root.yaw
        pitch: root.pitch
        zoom: root.zoom
        spin: root.spin + (1 - root.opening) * 95
        perspective: root.projection * root.opening
        objectFocus: camera.value(0)
        controlsFocus: camera.value(1)
        dockFocus: camera.value(2)
        kind: root.sculptureKind
        app: root.chosenApp
        lift: root.layerIndex === 3 && input.pressed && M3Motion.detailActiveFor(root)
            ? Math.max(0, 1 - M3Motion.pressScale * 0.82) : 1
        wifi: root.previewWifi
        bluetooth: root.previewBluetooth
        brightness: root.lightLevel
        volume: root.soundLevel

        Behavior on lift {
            enabled: M3Motion.detailActiveFor(root) && M3Motion.pressScale > 0
            M3.SpatialAnim { speed: M3Motion.fast }
        }
    }

    MouseArea {
        id: input

        property real startX: 0
        property real startY: 0
        property real startYaw: 0
        property real startPitch: 0
        property real startSpin: 0
        property int picked: 0
        property bool moved: false
        readonly property bool meter: picked === 12 || picked === 13
        anchors.fill: parent
        enabled: !root.sampling
        cursorShape: root.canOrbit ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor
        preventStealing: root.canOrbit || meter
        onPressed: mouse => {
            root.forceActiveFocus(Qt.MouseFocusReason);
            root.pointerFocus = true;
            root.finish();
            startX = mouse.x;
            startY = mouse.y;
            startYaw = root.yaw;
            startPitch = root.pitch;
            startSpin = root.spin;
            moved = false;
            picked = scene.pick(mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
            if (!pressed)
                return;
            const dx = mouse.x - startX;
            const dy = mouse.y - startY;
            if (!moved && Math.abs(dx) + Math.abs(dy) < M3Tokens.dp(4))
                return;
            moved = true;
            if (meter) {
                root.adjust(picked, mouse.x, mouse.y);
            } else {
                const speed = root.layerIndex === 1 ? 360 : 150;
                root.turn(dx * speed / Math.max(1, width), 100 * dy / Math.max(1, height),
                    startYaw, startPitch, startSpin);
            }
        }
        onReleased: mouse => {
            if (!moved && containsMouse && picked === scene.pick(mouse.x, mouse.y))
                root.activate(picked, mouse.x, mouse.y);
            picked = 0;
        }
        onCanceled: picked = 0
    }

    Loader {
        id: sample
        anchors.fill: parent
        active: root.sampling && root.visible
        sourceComponent: SpatialMotionSample {
            kind: root.sculptureKind
            onNextShape: root.sculptureKind = (root.sculptureKind + 1) % 3
        }
    }

    M3.FocusIndicator {
        inset: true
        radius: M3Tokens.shape.large
        active: root.activeFocus && !root.pointerFocus
    }
}
