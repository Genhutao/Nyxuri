import QtQuick
import QtTest
import Quickshell
import qs.services
import "imports/qs/plugins/desktopcards"

Window {
    id: win

    width: 960
    height: 640
    visible: true
    readonly property Item canvas: DesktopPresentationService.hostFor("A")?.children.find(
        child => "inputSlot0" in child) ?? null

    DesktopCardHost {}
    TestEvent { id: hand }

    Component.onCompleted: {
        Quickshell.screens = [{name:"A"}];
        UiPreferences.preferencesReady = true;
        UiPreferences.setSidebarClockStyle("spatial");
        SystemCardService.setDesktopVisible("time", true, "A");
        SystemCardService.setDesktopScreenPosition("time", 0.1, 0.1, false);
    }
    Timer {
        interval: 60
        running: true
        repeat: true
        property int step: 0
        property int writes: 0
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
            const surface = win.canvas;
            switch (step) {
            case 0: {
                if (!surface?.allActiveCardsPresented || surface.screenTransitionActive) return;
                writes = UiPreferences.layoutWrites;
                hand.mousePress(surface, 142, 127, Qt.LeftButton, Qt.NoModifier, 0);
                hand.mouseMove(surface, 244, 284, 0, Qt.LeftButton, Qt.NoModifier);
                if (!surface.anyCardDragging || !surface.collisionDraggedId) return Qt.exit(61);
                // Mode changes must not re-enter SystemCardService.state or
                // promote a temporary collision preview to saved coordinates.
                SystemCardService.setGlobalDesktopLayoutMode("screenTopRight");
                hand.mouseRelease(surface, 244, 284, Qt.LeftButton, Qt.NoModifier, 0);
                const saved = SystemCardService.card("time").desktop.screen;
                if (saved.xNorm !== 0.1 || saved.yNorm !== 0.1 || UiPreferences.layoutWrites !== writes + 1
                    || surface.anyCardDragging || surface.collisionDraggedId)
                    return Qt.exit(62);
                break;
            }
            case 1:
                if (surface.screenTransitionActive || UiPreferences.layoutWrites < writes + 2) return;
                if (UiPreferences.layoutWrites !== writes + 2 || surface.inputSlot0.x < win.width / 2)
                    return Qt.exit(63);
                // Repeater retires the last window before its deferred work
                // runs. Exercise repeated retirement within the same event.
                SystemCardService.setDesktopVisible("time", false);
                for (let i = 0; i < 8; ++i) {
                    SystemCardService.setDesktopVisible("time", true, "A");
                    SystemCardService.setDesktopVisible("time", false);
                }
                break;
            case 2:
                if (surface || DesktopPresentationService.hostFor("A")) return Qt.exit(64);
                SystemCardService.setGlobalDesktopLayoutMode("free");
                SystemCardService.setDesktopVisible("time", true, "A");
                SystemCardService.setDesktopScreenPosition("time", 0.1, 0.1, false);
                break;
            case 3:
                if (!surface?.allActiveCardsPresented || surface.screenTransitionActive) return;
                if (surface.inputSlot0.x !== 96 || surface.inputSlot0.y !== 64) return Qt.exit(65);
                return Qt.exit(0);
            }
            ++step;
        }
    }
    Timer { interval: 9000; running: true; onTriggered: Qt.exit(99) }
}
