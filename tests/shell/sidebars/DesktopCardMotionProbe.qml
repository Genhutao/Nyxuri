import QtQuick
import QtTest
import qs.commons
import qs.services
import "imports/qs/plugins/desktopcards"

Window {
    id: win

    width: 960
    height: 640
    visible: true
    color: Appearance.m3colors.m3surface
    property int solves: 0
    property int writes: 0
    readonly property Item clockSlot: canvas.inputSlot0
    readonly property Item networkSlot: canvas.inputSlot6

    TestEvent { id: hand }
    DesktopCardCanvas {
        id: canvas
        anchors.fill: parent
        screenName: "A"
        scene: null
        onCollisionResultChanged: ++win.solves
    }

    function find(node, key) {
        if (!node)
            return null;
        if (key in node)
            return node;
        for (const child of node.children) {
            const found = find(child, key);
            if (found)
                return found;
        }
        return null;
    }
    function move(x, y, buttons = Qt.NoButton) {
        hand.mouseMove(canvas, x, y, 0, buttons, Qt.NoModifier);
    }
    function interrupt(reason) {
        const before = UiPreferences.layoutWrites;
        const card = win.find(win.clockSlot, "dragOffsetX");
        hand.mousePress(canvas, 758, 436, Qt.LeftButton, Qt.NoModifier, 0);
        win.move(665, 292, Qt.LeftButton);
        if (!card.dragging || canvas.collisionDraggedId !== "time")
            return false;
        let expectedWrites = before;
        switch (reason) {
        case "lock": GlobalStates.screenLocked = true; break;
        case "disabled": card.enabled = false; break;
        case "hidden": canvas.visible = false; break;
        case "transfer": SystemCardDragSession.visualHandoffPending = true; break;
        case "automatic": SystemCardService.setGlobalDesktopLayoutMode("screenTopRight"); ++expectedWrites; break;
        case "unload": SystemCardService.setDesktopVisible("time", false); ++expectedWrites; break;
        }
        hand.mouseRelease(canvas, 665, 292, Qt.LeftButton, Qt.NoModifier, 0);
        if (UiPreferences.layoutWrites !== expectedWrites || canvas.collisionDraggedId
            || Object.keys(canvas.collisionPreviewPositions).length || canvas.anyCardDragging)
            return false;
        if (reason === "unload")
            return true;
        GlobalStates.screenLocked = false;
        card.enabled = true;
        canvas.visible = true;
        SystemCardDragSession.visualHandoffPending = false;
        SystemCardService.setGlobalDesktopLayoutMode("free");
        return !card.dragging && win.clockSlot.x === 648 && win.clockSlot.y === 312;
    }
    Component.onCompleted: {
        UiPreferences.preferencesReady = true;
        UiPreferences.setSidebarClockStyle("spatial");
        SystemCardService.setDesktopVisible("time", true, "A");
        SystemCardService.setDesktopScreenPosition("time", 0.1, 0.1, false);
        SystemCardService.setDesktopVisible("network", true, "A");
        SystemCardService.setDesktopScreenPosition("network", 0.45, 0.1, false);
        writes = UiPreferences.layoutWrites;
    }

    // Automatic checks
    Timer {
        interval: 60
        running: true
        repeat: true
        property int step: 0
        property int beforeTouch: 0
        property var seq
        property Item leavingPose
        property real angleBefore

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
            const clock = win.find(win.clockSlot, "dragOffsetX");
            const picker = win.find(win.networkSlot, "clicks");
            const fb = win.find(win.clockSlot, "engaged");
            const nf = win.find(win.networkSlot, "engaged");
            const pose = fb?.item;
            switch (step) {
            case 0:
                if (!clock || !picker || !fb || !nf || !canvas.allActiveCardsPresented)
                    return Qt.exit(10);
                if (fb.item || nf.item || clock.width !== 312 || clock.height !== 328)
                    return Qt.exit(11);
                win.move(135, 127);
                break;
            case 1: {
                if (!pose || pose.progress < 1)
                    return;
                const face = clock.children[0];
                const before = face.mapToItem(canvas, 0, 0);
                if (pose.dx >= 0 || pose.dy >= 0 || pose.tilt.angle <= 0)
                    return Qt.exit(12);
                win.move(252, 228);
                if (pose.tilt.angle !== 0)
                    return Qt.exit(13);
                win.move(385, 379);
                const after = face.mapToItem(canvas, 0, 0);
                const hit = clock.mapToItem(canvas, 0, 0);
                if (pose.dx <= 0 || pose.dy <= 0 || Math.abs(before.x - after.x) < 0.5
                    || hit.x !== 96 || hit.y !== 64 || clock.scale !== 1)
                    return Qt.exit(14);
                const subtle = pose.tilt.angle;
                Appearance.detailMotion = "expressive";
                if (pose.tilt.angle <= subtle)
                    return Qt.exit(15);
                Appearance.spatialDepth = 1.5;
                if (pose.tilt.angle > 4.21)
                    return Qt.exit(16);
                // Reverse an exit in place without a fresh object or jump.
                win.move(8, 8);
                if (fb.engaged || fb.item !== pose)
                    return Qt.exit(17);
                win.move(385, 379);
                if (fb.item !== pose)
                    return Qt.exit(18);
                Appearance.motionSpeedScale = 0.5;
                leavingPose = pose;
                angleBefore = pose.tilt.angle;
                Appearance.spatialView = "flat";
                if (!M3Motion.projecting || fb.item !== pose) return Qt.exit(56);
                break;
            }
            case 2: {
                if (M3Motion.projection === 1) return;
                if (!pose || pose !== leavingPose || pose.tilt.angle <= 0 || pose.tilt.angle >= angleBefore)
                    return Qt.exit(57);
                const current = pose.tilt.angle;
                Appearance.spatialView = "perspective";
                if (fb.item !== pose || Math.abs(current - pose.tilt.angle) > 0.0001)
                    return Qt.exit(58);
                break;
            }
            case 3:
                if (M3Motion.projecting) return;
                if (!pose || pose !== leavingPose || Math.abs(angleBefore - pose.tilt.angle) > 0.0001)
                    return Qt.exit(59);
                Appearance.spatialView = "flat";
                break;
            case 4: {
                if (M3Motion.projecting) return;
                const face = clock.children[0];
                if (fb.item || face.scale !== 1 || face.mapToItem(canvas, 0, 0).x !== 96)
                    return Qt.exit(19);
                Appearance.spatialView = "perspective";
                break;
            }
            case 5: {
                if (M3Motion.projection === 0) return;
                if (!pose || pose.progress !== 1 || pose.depth !== M3Motion.spatialAmount)
                    return Qt.exit(60);
                Appearance.motionSpeedScale = 1;
                Appearance.spatialDepth = 0;
                if (fb.item) return Qt.exit(20);
                Appearance.spatialDepth = 1;
                Appearance.travelScale = 0;
                if (fb.item) return Qt.exit(21);
                Appearance.travelScale = 1;
                Appearance.detailMotion = "off";
                if (fb.item) return Qt.exit(22);
                Appearance.detailMotion = "subtle";
                CompositorDriver.fullscreenOutputs = {B:true};
                if (!fb.item) return Qt.exit(23);
                CompositorDriver.fullscreenOutputs = {A:true};
                if (fb.item || !clock.visible || !win.find(clock, "formattedTime")) return Qt.exit(24);
                CompositorDriver.fullscreenOutputs = {};
                Battery.isLowAndNotCharging = true;
                if (fb.item) return Qt.exit(25);
                Battery.isPluggedIn = true;
                if (!fb.item) return Qt.exit(26);
                GlobalStates.screenLocked = true;
                if (fb.item) return Qt.exit(27);
                GlobalStates.screenLocked = false;
                if (UiPreferences.layoutWrites !== win.writes) return Qt.exit(28);
                hand.mousePress(canvas, 385, 379, Qt.LeftButton, Qt.NoModifier, 0);
                break;
            }
            case 6: {
                if (!pose || !fb.pressed || clock.dragging) return Qt.exit(29);
                if (pose.pressure < 0.8) return;
                win.move(423, 405, Qt.LeftButton);
                if (!clock.dragging || clock.dragOffsetX !== 289 || clock.dragOffsetY !== 315
                    || win.clockSlot.x !== 136 || win.clockSlot.y !== 88)
                    return Qt.exit(30);
                const count = win.solves;
                win.move(424, 406, Qt.LeftButton);
                if (win.solves !== count || clock.rawDragX !== 135 || clock.dragX !== 136)
                    return Qt.exit(31);
                win.move(463, 426, Qt.LeftButton);
                if (!win.networkSlot.previewTarget || win.networkSlot.previewProgress >= 1
                    || win.clockSlot.z <= win.networkSlot.z)
                    return Qt.exit(54);
                Appearance.reducedMotion = true;
                if (fb.item || !clock.dragging) return Qt.exit(32);
                const guides = win.find(canvas, "highlightRect");
                if (!guides.active || guides.opacity !== 1 || win.networkSlot.previewTarget
                    || win.networkSlot.x !== win.networkSlot.visualScreenX || win.networkSlot.y !== win.networkSlot.visualScreenY)
                    return Qt.exit(55);
                PersonalizationConfig.desktopCardGridSnapEnabled = false;
                win.move(516, 488, Qt.LeftButton);
                if (win.clockSlot.x !== 227 || win.clockSlot.y !== 173) return Qt.exit(33);
                win.move(2, 2, Qt.LeftButton);
                if (win.clockSlot.x !== 0 || win.clockSlot.y !== 0) return Qt.exit(34);
                win.move(958, 628, Qt.LeftButton);
                if (win.clockSlot.x !== 648 || win.clockSlot.y !== 312) return Qt.exit(35);
                hand.mouseRelease(canvas, 958, 628, Qt.LeftButton, Qt.NoModifier, 0);
                const saved = SystemCardService.card("time").desktop.screen;
                if (clock.dragging || win.clockSlot.z || fb.item || canvas.collisionDraggedId || UiPreferences.layoutWrites !== win.writes + 1
                    || saved.xNorm !== 648 / canvas.width || saved.yNorm !== 312 / canvas.height)
                    return Qt.exit(36);
                Appearance.reducedMotion = false;
                win.move(615, 188);
                break;
            }
            case 7:
                if (fb.item || !nf.item || nf.item.progress < 1) return;
                if (!nf.item.managedSurface || !nf.item.visible || nf.item.dx >= 0
                    || picker.mapToItem(canvas, 0, 0).x !== win.networkSlot.x)
                    return Qt.exit(37);
                // The exact outer pixel remains clickable, with no stale press.
                hand.mouseClick(picker, picker.width - 1, 72, Qt.LeftButton, Qt.NoModifier, 0);
                if (picker.clicks !== 1 || nf.pressed) return Qt.exit(38);
                win.move(1, 1);
                break;
            case 8: {
                if (nf.item) return;
                win.move(758, 436);
                if (!fb.item) return Qt.exit(39);
                hand.mouseClick(canvas, 758, 436, Qt.RightButton, Qt.NoModifier, 0);
                const menu = clock.data.find(item => "closePolicy" in item);
                if (!menu?.visible || fb.item || clock.dragging) return Qt.exit(43);
                menu.close();
                break;
            }
            case 9: {
                const menu = clock.data.find(item => "closePolicy" in item);
                if (menu.visible) return;
                SystemCardService.setGlobalDesktopLayoutMode("screenTopRight");
                const before = UiPreferences.layoutWrites;
                hand.mousePress(canvas, 758, 436, Qt.LeftButton, Qt.NoModifier, 0);
                win.move(650, 308, Qt.LeftButton);
                hand.mouseRelease(canvas, 650, 308, Qt.LeftButton, Qt.NoModifier, 0);
                if (clock.canDrag || clock.dragging || UiPreferences.layoutWrites !== before
                    || win.clockSlot.x !== 648 || win.clockSlot.y !== 312)
                    return Qt.exit(44);
                SystemCardService.setGlobalDesktopLayoutMode("free");
                win.move(758, 436);
                if (!fb.item) return Qt.exit(45);
                SystemCardDragSession.visualHandoffPending = true;
                if (fb.item || clock.visible) return Qt.exit(40);
                SystemCardDragSession.visualHandoffPending = false;
                win.move(758, 438);
                if (!fb.item) return Qt.exit(41);
                if (!win.interrupt("lock")) return Qt.exit(46);
                if (!win.interrupt("hidden")) return Qt.exit(47);
                if (!win.interrupt("automatic")) return Qt.exit(48);
                if (!win.interrupt("disabled")) return Qt.exit(50);
                if (!win.interrupt("transfer")) return Qt.exit(51);
                break;
            }
            case 10:
                beforeTouch = UiPreferences.layoutWrites;
                seq = hand.touchEvent(canvas);
                seq.press(0, canvas, 758, 436);
                seq.commit();
                break;
            case 11:
                seq.move(0, canvas, 632, 350);
                seq.commit();
                break;
            case 12:
                seq.move(0, canvas, 530, 427);
                seq.commit();
                break;
            case 13:
                if (!clock.dragging || win.clockSlot.x !== 420 || win.clockSlot.y !== 303)
                    return Qt.exit(52);
                seq.release(0, canvas, 530, 427);
                seq.commit();
                break;
            case 14:
                if (clock.dragging || UiPreferences.layoutWrites !== beforeTouch + 1 || canvas.collisionDraggedId)
                    return Qt.exit(53);
                SystemCardService.setDesktopScreenPosition("time", 648 / canvas.width, 312 / canvas.height, false);
                break;
            case 15:
                if (!win.interrupt("unload")) return Qt.exit(49);
                SystemCardService.setDesktopVisible("network", false);
                break;
            case 16:
                if (clock || picker) return Qt.exit(42);
                return Qt.exit(0);
            }
            ++step;
        }
    }
    Timer { interval: 9000; running: true; onTriggered: Qt.exit(99) }
}
