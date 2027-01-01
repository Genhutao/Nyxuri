import QtQuick
import QtTest
import qs.commons
import qs.ui.m3 as M3

Window {
    id: win

    width: 720
    height: 280
    visible: true
    property int actions: 0
    property int iconClicks: 0
    readonly property Item face: action.children[0]
    readonly property Item iconFace: icon.children[0]
    readonly property Item label: face.motionGlyph.parent.children.find(item => item !== face.motionGlyph && "role" in item)
    readonly property Item tint: face.children.find(item => "lighting" in item)
    readonly property Item plainFace: plain.children[0]
    readonly property Item shadow: face.children.find(item => "shadowColor" in item)
    readonly property bool software: face.GraphicsInfo.api === GraphicsInfo.Software

    M3.Button {
        id: action

        x: 32
        y: 48
        size: "m"
        icon: "favorite"
        text: "Save"
        variant: "elevated"
        onClicked: ++win.actions
    }
    M3.IconButton {
        id: icon

        x: 292
        y: 32
        size: "l"
        variant: "tonal"
        icon: "settings"
        onClicked: ++win.iconClicks
    }
    M3.Button {
        id: plain

        x: 420
        y: 48
        width: 268
        text: "A wide label"
        variant: "filled"
    }
    Loader {
        id: ephemeral

        y: 150
        active: false
        sourceComponent: M3.IconButton {
            icon: "edit"
            forceHovered: true
        }
    }
    TestEvent { id: hand }

    function move(item, x, y) {
        hand.mouseMove(item, x, y, 0, Qt.NoButton, Qt.NoModifier);
    }
    function origin(item) {
        return item.mapToItem(win.contentItem, 0, 0);
    }
    Component.onCompleted: {
        Appearance.detailMotion = "expressive";
        Appearance.spatialDepth = 1;
        win.requestActivate();
    }

    Timer {
        interval: 45
        repeat: true
        running: true
        property int step: 0
        property point labelOrigin
        property point glyphOrigin
        property point wideOrigin
        property real initialWidth: 0
        property var originalPose
        property var originalShadow
        property real blurRadius: 0

        // QtTest pumps events inside touch commits and key presses. On a
        // slow frame the same step may otherwise dispatch the input twice.
        property bool dispatching: false
        onTriggered: {
            if (dispatching)
                return;
            dispatching = true;
            try {
                advance();
            } finally {
                dispatching = false;
            }
        }

        function advance() {
            const pose = win.face._pose;
            const glyph = win.face.motionGlyph;
            switch (step) {
            case 0:
                if (pose || win.iconFace._pose || glyph.transform.length !== 1) return Qt.exit(10);
                labelOrigin = win.origin(win.label);
                glyphOrigin = win.origin(glyph);
                initialWidth = action.width;
                win.move(action, 4, 8);
                break;
            case 1: {
                if (!pose || pose.strength < 0.2) return;
                if (pose.dx >= 0 || pose.dy >= 0 || pose.angle <= 0 || pose.angle > 12
                    || win.origin(glyph).x >= glyphOrigin.x || glyph.transform.length !== 3)
                    return Qt.exit(11);
                if (win.tint.lighting !== pose.ramp || win.face.shadowBias >= 0
                    || win.tint.activeOpacity !== M3Tokens.stateOpacity.hover)
                    return Qt.exit(12);
                if (win.software) {
                    if (win.shadow.active || win.shadow.item) return Qt.exit(32);
                } else {
                    originalShadow = win.shadow.item;
                    if (!originalShadow?.cached || originalShadow.x <= 0 || originalShadow.y <= 0) return Qt.exit(33);
                    blurRadius = originalShadow.blur;
                }
                win.move(action, action.width - 3, action.height - 5);
                if (pose.dx <= 0 || pose.dy <= 0 || win.origin(glyph).x <= glyphOrigin.x
                    || win.origin(win.label) !== labelOrigin || action.width !== initialWidth || action.scale !== 1)
                    return Qt.exit(13);
                if (!win.software && originalShadow.x >= 0) return Qt.exit(34);
                // Reverse a hover exit in the same event, then the global
                // projection while intermediate. The symbol must not remount.
                win.move(win.contentItem, 4, 4);
                win.move(action, action.width - 3, action.height - 5);
                if (win.face._pose !== pose) return Qt.exit(14);
                originalPose = pose;
                Appearance.motionSpeedScale = 0.5;
                Appearance.spatialView = "flat";
                if (!M3Motion.projecting || win.face._pose !== pose) return Qt.exit(15);
                break;
            }
            case 2: {
                if (M3Motion.projection === 1) return;
                if (!pose || pose !== originalPose || pose.angle <= 0 || pose.angle >= 12)
                    return Qt.exit(16);
                const position = win.origin(glyph);
                Appearance.spatialView = "perspective";
                if (win.origin(glyph) !== position || win.origin(win.label) !== labelOrigin)
                    return Qt.exit(17);
                break;
            }
            case 3:
                if (M3Motion.projecting || pose?.response.running) return;
                if (!pose || pose !== originalPose || pose.strength !== 0 || pose.angle !== 0
                    || M3Motion.projection !== 1 || win.origin(glyph) !== glyphOrigin)
                    return Qt.exit(18);
                // A resting hover keeps only the faint moving highlight.
                win.move(action, 5, 13);
                if (pose.dx >= 0 || pose.shade <= 0 || pose.shade >= 0.5 || pose.response.running
                    || pose.angle !== 0 || win.origin(glyph) !== glyphOrigin) return Qt.exit(36);
                Appearance.spatialView = "flat";
                break;
            case 4:
                if (M3Motion.projecting) return;
                if (pose || win.tint.lighting || !win.tint.active || glyph.transform.length !== 1
                    || win.origin(glyph) !== glyphOrigin || win.origin(win.label) !== labelOrigin)
                    return Qt.exit(19);
                if (!win.software && (win.shadow.item !== originalShadow || originalShadow.x !== 0
                    || originalShadow.y !== 0 || originalShadow.blur !== blurRadius)) return Qt.exit(35);
                hand.mouseClick(action, action.width - 1, 18, Qt.LeftButton, Qt.NoModifier, 0);
                if (win.actions !== 1 || win.face._pose) return Qt.exit(20);
                win.move(icon, 78, 31);
                Appearance.motionSpeedScale = 1;
                Appearance.spatialView = "perspective";
                break;
            case 5:
                if (M3Motion.projection === 0) return;
                if (!win.iconFace._pose || win.iconFace._pose.shade <= 0) return Qt.exit(21);
                Appearance.lowPower = true;
                if (win.iconFace._pose || win.iconFace.motionGlyph.transform.length !== 1 || M3Motion.projecting)
                    return Qt.exit(22);
                Appearance.lowPower = false;
                hand.mousePress(icon, 78, 31, Qt.LeftButton, Qt.NoModifier, 0);
                break;
            case 6:
                if (win.iconFace.motionGlyph.scale >= 0.99 || win.iconFace._pose?.strength !== 1) return;
                if (win.iconFace._pose.angle <= 0) return Qt.exit(37);
                hand.mouseRelease(icon, 78, 31, Qt.LeftButton, Qt.NoModifier, 0);
                if (!win.iconFace._pose?.response.running) return Qt.exit(38);
                break;
            case 7:
                if (win.iconFace._pose?.response.running || win.iconFace.motionGlyph.scale !== 1) return;
                if (win.iconClicks !== 1 || win.iconFace._pose?.angle !== 0 || win.iconFace._pose.lift !== 0)
                    return Qt.exit(39);
                // Also cover press + release without an intervening frame.
                hand.mouseClick(icon, 78, 31, Qt.LeftButton, Qt.NoModifier, 0);
                if (win.iconFace._pose?.angle <= 0) return Qt.exit(40);
                Appearance.reducedMotion = true;
                if (win.iconClicks !== 2 || win.iconFace._pose || win.iconFace.motionGlyph.scale !== 1 || icon.scale !== 1)
                    return Qt.exit(23);
                Appearance.reducedMotion = false;
                win.move(win.contentItem, 4, 4);
                action.forceActiveFocus(Qt.TabFocusReason);
                hand.keyPress(Qt.Key_Space, Qt.NoModifier, 0);
                if (!win.face.keyHeld || !win.face._pose || win.actions !== 2) return Qt.exit(24);
                plain.forceActiveFocus(Qt.TabFocusReason);
                if (win.face.keyHeld || win.face._pose || glyph.scale !== 1) return Qt.exit(25);
                hand.keyRelease(Qt.Key_Space, Qt.NoModifier, 0);
                wideOrigin = win.origin(plain);
                win.move(plain, plain.width - 3, 12);
                break;
            case 8:
                if (!win.plainFace._pose || win.plainFace._pose.shade <= 0) return;
                if (plain.width !== 268 || plain.scale !== 1 || win.origin(plain) !== wideOrigin
                    || win.plainFace.motionGlyph.visible || win.actions !== 2)
                    return Qt.exit(26);
                win.move(icon, 37, 33);
                icon.enabled = false;
                if (win.iconFace._pose || win.iconFace.motionGlyph.transform.length !== 1) return Qt.exit(27);
                icon.enabled = true;
                win.move(icon, 38, 34);
                icon.visible = false;
                if (win.iconFace._pose || win.iconFace.motionGlyph.transform.length !== 1) return Qt.exit(28);
                icon.visible = true;
                win.move(win.contentItem, 4, 4);
                win.move(icon, 39, 35);
                for (let i = 0; i < 16; ++i) {
                    Appearance.travelScale = 0;
                    if (win.iconFace._pose || win.iconFace.motionGlyph.transform.length !== 1) return Qt.exit(29);
                    Appearance.travelScale = 1;
                    if (!win.iconFace._pose || win.iconFace.motionGlyph.transform.length !== 3) return Qt.exit(30);
                    ephemeral.active = true;
                    ephemeral.active = false;
                }
                break;
            case 9:
                if (!win.iconFace._pose || win.iconFace._pose.response.running) return;
                if (win.iconFace._pose.angle !== 0) return Qt.exit(41);
                win.move(win.contentItem, 4, 4);
                break;
            case 10:
                if (win.iconFace._pose || win.plainFace._pose) return;
                if (win.iconFace.motionGlyph.transform.length !== 1 || win.actions !== 2) return Qt.exit(31);
                // Distinct completion codes survive a QML runner which
                // suppresses debug output or exits early before the test.
                return Qt.exit(win.software ? 80 : 81);
            }
            ++step;
        }
    }
    Timer { interval: 10000; running: true; onTriggered: Qt.exit(99) }
}
