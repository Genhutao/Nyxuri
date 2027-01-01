import QtQuick
import QtTest
import Quickshell
import qs.commons
import qs.services
import "widgets"

Window {
    id: win
    width: 720
    height: 460
    color: M3Tokens.color.m3surface
    visible: true
    property string edge: "top"
    property var axes: ({position:edge, iconScale:1, fontScale:1})
    TestEvent { id: hand }
    DocktoPanel {
        id: panel
        widgetBar: win
        x: 24
        y: 48
    }
    ActiveWindow {
        id: activeWindow
        widgetBar: win
        vertical: win.edge === "left"
        widgetEntry: ({overrides:{showIcon:true, colorizeIcons:true, useFixedWidth:true}})
        x: 82
        y: 212
    }
    Taskbar {
        id: tasks
        widgetBar: win
        widgetEntry: ({overrides:{onlySameOutput:false, onlyActiveWorkspace:false}})
        x: 88
        y: 262
    }

    QsMenuEntry { id: disabled; text: "Disabled"; enabled: false }
    QsMenuEntry { id: check; text: "Item <b>literal</b>"; buttonType: QsMenuButtonType.CheckBox; checkState: Qt.Checked }
    QsMenuEntry { id: leaf; text: "Leaf" }
    QsMenuEntry { id: nested; text: "Submenu"; entries: [leaf] }
    QsMenuEntry { id: divider; isSeparator: true }
    QsMenuEntry { id: last; text: "Last" }
    QsMenuHandle { id: tree; entries: [disabled, check, nested, divider, leaf, leaf, leaf, leaf, last] }
    SysTrayMenu {
        id: menu
        x: 376
        y: 22
        trayItemMenuHandle: tree
        widgetBar: win
        trayItemId: "test"
    }

    function find(node, key, value) {
        if (!node || !node.visible)
            return null;
        if (key in node && (value === undefined || node[key] === value))
            return node;
        for (let child of node.children ?? []) {
            const hit = find(child, key, value);
            if (hit)
                return hit;
        }
        return null;
    }
    function click(node, button) {
        hand.mouseClick(node, node.width/2, node.height/2, button, Qt.NoModifier, 0);
    }
    Component.onCompleted: {
        CompositorDriver.windows = [{appId:"Alpha.desktop", id:3, title:"C"}, {appId:"alpha", id:1, title:"A"},
            {appId:"ALPHA", id:2, title:"B"}, {appId:"Delta", id:4, title:"D", iconPath:"image://icon/application-x-executable"}];
        CompositorDriver.focusedWindow = CompositorDriver.windows[1];
        menu.open();
    }

    Timer {
        interval: 120
        running: true
        repeat: true
        property int step: 0
        onTriggered: {
            ++step;
            switch (step) {
            case 1:
                if (!menu.visible || menu.depth !== 1 || GlobalStates.activeContextMenuCount !== 1) return Qt.exit(10);
                if (menu.height > 321 || !find(menu, "contentOverflows", true)) return Qt.exit(11);
                if (panel.activeUnpinned.length !== 1 || panel.appEntryFor("alpha").toplevels.length !== 3) return Qt.exit(12);
                if (find(menu, "labelText", "Disabled")?.enabled !== false) return Qt.exit(13);
                if (!find(menu, "labelText", check.text)?.hasSpecialInteraction) return Qt.exit(14);
                const unknown = find(panel, "appId", "Delta");
                if (!unknown || !find(unknown, "text", "apps") || !find(unknown, "resolvedSource", "")) return Qt.exit(36);
                if (!find(activeWindow, "text", "apps") || !find(tasks, "applicationId", "Delta")) return Qt.exit(39);
                IconThemeService.available = {"Delta":"data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="};
                break;
            case 4:
                const icon = find(panel, "applicationId", "Delta");
                if (!icon?.hasArtwork || find(icon, "text", "apps")) return Qt.exit(37);
                IconThemeService.available = {};
                if (icon.hasArtwork || !find(icon, "text", "apps")) return Qt.exit(38);
                hand.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
                if (!find(menu, "labelText", "Pin")?.activeFocus) return Qt.exit(15);
                hand.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
                if (!find(menu, "labelText", check.text)?.activeFocus) return Qt.exit(16);
                hand.keyClick(Qt.Key_End, Qt.NoModifier, 0);
                if (!find(menu, "labelText", "Last")?.activeFocus || find(menu, "contentOverflows")?.contentY <= 0)
                    return Qt.exit(17);
                hand.keyClick(Qt.Key_Home, Qt.NoModifier, 0);
                hand.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
                hand.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
                hand.keyClick(Qt.Key_Right, Qt.NoModifier, 0);
                if (menu.depth !== 2) return Qt.exit(18);
                break;
            case 5:
                if (!find(menu, "labelText", "Back")) return Qt.exit(19);
                hand.keyClick(Qt.Key_Left, Qt.NoModifier, 0);
                if (menu.depth !== 1) return Qt.exit(20);
                menu.close();
                menu.open();
                if (GlobalStates.activeContextMenuCount !== 1) return Qt.exit(21);
                break;
            case 8:
                click(find(menu, "labelText", check.text), Qt.LeftButton);
                if (check.hits !== 1 || menu.menuOpen) return Qt.exit(22);
                break;
            case 12:
                if (GlobalStates.activeContextMenuCount || menu.visible) return Qt.exit(23);
                const alpha = find(panel, "appId", "alpha");
                click(alpha, Qt.LeftButton);
                click(alpha, Qt.LeftButton);
                if (CompositorDriver.requests.join() !== "2,3") return Qt.exit(24);
                click(find(panel, "appId", "beta"), Qt.MiddleButton);
                if (ApplicationService.lastApp !== "beta") return Qt.exit(25);
                click(alpha, Qt.RightButton);
                if (GlobalStates.activeContextMenuCount !== 1 || DockPinned.lastPin) return Qt.exit(26);
                break;
            case 15:
                if (!find(panel, "labelText", "Unpin from dock") || !find(panel, "labelText", "C")) return Qt.exit(27);
                GlobalStates.screenLocked = true;
                if (GlobalStates.activeContextMenuCount) return Qt.exit(28);
                GlobalStates.screenLocked = false;
                win.edge = "left";
                break;
            case 16:
                if (panel.height < panel.width * 3) return Qt.exit(29);
                Appearance.animationsEnabled = false;
                menu.open();
                menu.close();
                if (menu.visible || GlobalStates.activeContextMenuCount) return Qt.exit(30);
                const x = panel.btnSize / 2;
                hand.mousePress(panel, x, x, Qt.LeftButton, Qt.NoModifier, 0);
                hand.mouseMove(panel, x, x + panel.pitch, 0, Qt.LeftButton, Qt.NoModifier);
                hand.mouseMove(panel, x, x + panel.pitch * 2, 0, Qt.LeftButton, Qt.NoModifier);
                if (!panel.dragging || panel._workOrder.join() !== "beta,gamma,alpha") return Qt.exit(31);
                hand.mouseRelease(panel, x, x + panel.pitch * 2, Qt.LeftButton, Qt.NoModifier, 0);
                break;
            case 17:
                if (panel.dragging || DockPinned.writes !== 1 || DockPinned.pinned.join() !== "beta,gamma,alpha") return Qt.exit(32);
                const mid = panel.btnSize / 2;
                hand.mousePress(panel, mid, mid, Qt.LeftButton, Qt.NoModifier, 0);
                hand.mouseMove(panel, mid, mid + panel.pitch, 0, Qt.LeftButton, Qt.NoModifier);
                hand.mouseMove(panel, mid, mid + panel.pitch * 2, 0, Qt.LeftButton, Qt.NoModifier);
                DockPinned.pinned = ["gamma", "beta", "alpha"];
                hand.mouseRelease(panel, mid, mid + panel.pitch * 2, Qt.LeftButton, Qt.NoModifier, 0);
                if (panel.dragging) return Qt.exit(33);
                menu.open();
                break;
            case 18:
                if (DockPinned.writes !== 1 || panel._workOrder.join() !== "gamma,beta,alpha") return Qt.exit(34);
                click(find(menu, "labelText", "Pin"), Qt.LeftButton);
                if (TrayService.pin !== "test" || GlobalStates.activeContextMenuCount) return Qt.exit(35);
                CompositorDriver.windows = [{appId:"org.nyxuri.Settings", title:"Settings", id:12,
                    iconPath:"image://icon/org.nyxuri.Settings?fallback=application-x-executable", workspaceId:1}];
                CompositorDriver.focusedWindow = CompositorDriver.windows[0];
                break;
            case 19:
                for (const view of [tasks, activeWindow, panel])
                    if (!find(view, "text", "settings") || !find(view, "resolvedSource", "")) return Qt.exit(40);
                const settingsTask = find(tasks, "applicationId", "org.nyxuri.Settings");
                click(settingsTask, Qt.LeftButton);
                const requests = CompositorDriver.requests;
                if (requests[requests.length - 1] !== 12) return Qt.exit(41);
                Qt.exit(0);
                break;
            }
        }
    }
    Timer { running: true; interval: 10000; onTriggered: Qt.exit(99) }
}
