import QtQuick
import QtTest
import qs.commons
import qs.services
import qs.plugins.sidebars.quicksettings

Window {
    id: win
    width: 640
    height: 810
    visible: true
    property int step: 0
    property var oldPage

    TestEvent { id: hand }
    QuickSettingsSidebar {
        id: panel
        anchors.fill: parent
    }

    function find(item, accept) {
        if (!item)
            return null;
        if (accept(item))
            return item;
        for (const child of item.children) {
            const found = find(child, accept);
            if (found)
                return found;
        }
        return null;
    }

    function tap(button) {
        const p = button.mapToItem(win.contentItem, button.width / 2, button.height / 2);
        hand.mouseClick(win.contentItem, p.x, p.y, Qt.LeftButton, Qt.NoModifier, 0);
    }

    function check(ok, label) {
        if (!ok)
            throw new Error("Quick detail step " + step + " " + label);
    }

    Component.onCompleted: {
        Appearance.detailMotion = "expressive";
        win.requestActivate();
    }
    Timer {
        interval: 25
        running: true
        repeat: true
        property bool dispatching: false
        onTriggered: {
            if (dispatching) return;
            dispatching = true;
            try {
                advance();
            } catch (error) {
                console.error(error);
                Qt.exit(7);
            } finally {
                dispatching = false;
            }
        }
        function advance() {
            const sound = win.find(panel, item => item.text === "Output" && item.clicked !== undefined);
            const power = win.find(panel, item => item.text === "Power" && item.clicked !== undefined);
            const host = win.find(panel, item => item.pair !== undefined && item.requested !== undefined);
            const page = panel.detailPage;
            const back = win.find(page, item => item.icon === "arrow_back" && item.clicked !== undefined);
            switch (win.step) {
            case 0:
                if (!sound || !panel.animateStack) return;
                win.check(!host && !page && !panel.secondaryHeight, "idle");
                sound.forceActiveFocus(Qt.TabFocusReason);
                hand.keyClick(Qt.Key_Space, Qt.NoModifier, 0);
                win.check(panel.activeSubView === "audio", "keyboard launch");
                break;
            case 1:
                if (!back || panel.detailExposure < 1 || !back.activeFocus) return;
                win.check(!host.raised && page.foreground && page.title === "Sound", "sound settled");
                win.oldPage = page;
                win.tap(power);
                win.check(panel.activeSubView === "idle" && host.route === "audio"
                    && !page.enabled && !page.foreground && !host.angle, "flat departure and input gate");
                break;
            case 2:
                if (!host.pair.previous) return;
                win.check(host.raised && host.route === "idle" && !!win.oldPage && !win.oldPage.enabled
                    && !win.oldPage.foreground, "outgoing content retained without input");
                break;
            case 3:
                if (host.busy || !back?.activeFocus) return;
                win.check(!host.pair.previous && !host.raised && page.title === "Idle management", "power and focus");
                win.tap(back);
                win.check(!panel.hasSubView && !!panel.detailPage && !panel.detailPage.enabled
                    && !panel.detailPage.foreground, "back retains only drawing");
                win.tap(power);
                win.check(panel.detailPage === page && page.foreground, "reopen owns same content");
                win.tap(back);
                break;
            case 4:
                if (panel.secondaryHeight > 0 || host) return;
                win.check(!panel.detailPage && power.activeFocus, "unload and restore focus");
                win.tap(sound);
                break;
            case 5:
                if (!host || panel.detailExposure < 1) return;
                win.tap(power);
                win.tap(sound);
                win.check(host.route === "audio" && !host.pair.previous, "early reversal");
                win.tap(power);
                Appearance.reducedMotion = true;
                win.check(!host.busy && !host.raised && host.route === "idle" && !host.pair.previous, "reduce in flight");
                win.height = 285;
                break;
            case 6:
                if (panel.primaryHeight || !back?.activeFocus) return;
                win.check(panel.secondaryHeight === panel.columnHeight, "compact detail");
                const scroll = win.find(page, item => item.manualPullDistance !== undefined);
                win.check(scroll.contentHeight > scroll.height, "compact scroll viewport");
                hand.mouseWheel(scroll, scroll.width / 2, scroll.height / 2, Qt.NoButton, Qt.NoModifier, 0, -120, 0);
                break;
            case 7:
                const moved = win.find(page, item => item.manualPullDistance !== undefined);
                if (moved.contentY <= moved.originY) return;
                win.check(back.activeFocus, "wheel keeps keyboard owner");
                hand.keyClick(Qt.Key_Space, Qt.NoModifier, 0);
                win.check(!panel.detailPage && !panel.secondaryHeight && !panel.detailGap, "compact immediate return");
                Appearance.reducedMotion = false;
                WidgetState.view = "audio";
                break;
            case 8:
                if (!panel.detailPage) return;
                Appearance.lowPower = true;
                win.check(!panel.primaryHeight && panel.secondaryHeight === panel.columnHeight, "stop partial reveal");
                Appearance.lowPower = false;
                win.check(!panel.primaryHeight && panel.secondaryHeight === panel.columnHeight && panel.detailExposure === 1,
                    "re-enable without stale size");
                WidgetState.opened = false;
                break;
            case 9:
                if (panel.panelPresented) return;
                win.check(!panel.contentRetained && !panel.detailPage && !host, "asleep");
                return Qt.exit(0);
            }
            ++win.step;
        }
    }
    Timer {
        interval: 9000
        running: true
        onTriggered: {
            console.error("quick detail timeout", win.step, panel.activeSubView, panel.detailExposure, panel.secondaryHeight, win.activeFocusItem);
            Qt.exit(99);
        }
    }
}
