import QtQuick
import QtTest
import qs.commons
import qs.services
import "."
import "launcher"
import "launcher/views"
import "launcher/edge"

Window {
    id: win
    width: 1040
    height: 630
    visible: true
    color: M3Tokens.color.m3surface
    property bool backingWindowVisible: true
    property int hits: 0
    property int step: 0
    property real firstAngle: 0
    property real firstScale: 0
    readonly property string png: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
    readonly property var pictures: ["A", "B", "C", "D", "E", "F"].map(title => ({title, path:title, preview:win.png}))

    TestEvent { id: hand }
    SpotlightStyle { id: look }
    AppGridView {
        id: apps
        x: 16; y: 16; width: 440; height: 212
        style: look
        selectedIndex: 0
        results: ["A", "Absent", "C", "D", "E", "A"].map(id => ({title:id, icon:id, appObject:{id, icon:id}}))
        onSelectionRequested: idx => selectedIndex = idx
        onActivationRequested: idx => ++win.hits
    }
    WallpaperGridView {
        id: wall
        x: 480; y: 16; width: 542; height: 225
        style: look
        selectedIndex: 0
        results: win.pictures
        activeMode: true
        wallpaperModel: ListModel {
            ListElement { wallpaperPath: "A" }
            ListElement { wallpaperPath: "B" }
            ListElement { wallpaperPath: "C" }
            ListElement { wallpaperPath: "D" }
            ListElement { wallpaperPath: "E" }
            ListElement { wallpaperPath: "F" }
        }
        onSelectionRequested: idx => selectedIndex = idx
        onActivationRequested: idx => ++win.hits
    }
    EdgeWallpaperList {
        id: reel
        y: 254
        anchors.horizontalCenter: parent.horizontalCenter
        maxAvailableWidth: 930
        maxAvailableHeight: 196
        results: win.pictures
        selectedIndex: 2
        onSelectionRequested: idx => selectedIndex = idx
        onActivationRequested: idx => ++win.hits
    }
    ExpressiveListItem {
        id: row
        x: 12; y: 504; width: 266; height: look.resultRowHeight
        modelData: ({title:"Missing app", appObject:{id:"Absent", icon:"Absent"}})
        index: 0
        selected: true
        cornerRadius: M3Tokens.shape.medium
        onActivationRequested: idx => ++win.hits
    }
    DockFloatBackground {
        id: shelf
        x: 300
        y: 506
        height: 88
        width: dock.width + 24
        contact: dock.x + dock.pointerAxis
        engagement: dock.engagement
        DockApps {
            id: dock
            anchors.centerIn: parent
        }
    }

    Component.onCompleted: {
        Appearance.detailMotion = "expressive";
        Appearance.motionSpeedScale = 0.75;
        IconThemeService.available = {A:png, B:png, C:png, D:png, E:png};
    }

    function find(node, key, value) {
        if (!node) return null;
        if (key in node && (value === undefined || node[key] === value)) return node;
        for (const child of node.children) {
            const item = find(child, key, value);
            if (item) return item;
        }
        return null;
    }
    function move(item, x, y) {
        hand.mouseMove(item, x, y, 0, Qt.NoButton, Qt.NoModifier);
    }
    function click(item, x, y) {
        hand.mouseClick(item, x, y, Qt.LeftButton, Qt.NoModifier, 0);
    }
    Timer { id: longPress; interval: 260 }
    function grab(item) {
        hand.mousePress(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, 0);
        longPress.restart();
    }
    function dragTo(item) {
        const point = item.mapToItem(dock, item.width / 2, item.height / 2);
        hand.mouseMove(dock, point.x, point.y, 0, Qt.LeftButton, Qt.NoModifier);
        return point;
    }

    Timer {
        running: true
        repeat: true
        interval: 25
        property bool dispatching: false
        property bool sawTurn: false
        // QtTest dispatches nested events while simulating pointer actions.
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
            const center = find(dock, "appKey", "C");
            const left = find(find(dock, "appKey", "B"), "inclination");
            const right = find(find(dock, "appKey", "D"), "inclination");
            const current = find(center, "inclination");
            const tile = apps.itemAtIndex(0);
            const icon = find(tile, "transforms");
            const wallTile = wall.itemAtIndex(1);
            const preview = find(wallTile, "transforms");
            switch (win.step) {
            case 0:
                if (!current || !left || !right || !icon || !preview || !find(tile, "hasArtwork", true)) return;
                if (icon.item || preview.item || shelf.reflection || !find(apps.itemAtIndex(1), "text", "apps")) return Qt.exit(10);
                win.move(center, center.width / 2, center.height / 2);
                break;
            case 1:
                if (dock.engagement < 1) return;
                if (!center.buttonHovered || current.inclination || left.inclination <= 0 || right.inclination >= 0) return Qt.exit(11);
                if (Math.abs(left.inclination + right.inclination) > 0.01 || !shelf.reflection) return Qt.exit(12);
                if (Math.abs(left.mapToItem(left.parent, 0, 0).y - left.mapToItem(left.parent, left.width, 0).y) < 0.01) return Qt.exit(13);
                if (find(find(dock, "appKey", "A"), "inclination")?.inclination) return Qt.exit(14);
                win.firstAngle = left.inclination;
                win.firstScale = current.scale;
                Appearance.spatialView = "flat";
                break;
            case 2:
                if (M3Motion.projection >= 0.98) return;
                const before = left.inclination;
                if (!(before > 0 && before < win.firstAngle) || !M3Motion.projecting) return Qt.exit(15);
                Appearance.spatialView = "perspective";
                if (Math.abs(left.inclination - before) > 0.001) return Qt.exit(16);
                break;
            case 3:
                if (M3Motion.projecting) return;
                if (Math.abs(left.inclination - win.firstAngle) > 0.05) return Qt.exit(17);
                Appearance.spatialView = "flat";
                break;
            case 4:
                if (M3Motion.projecting) return;
                if (left.inclination || right.inclination || current.scale <= 1 || shelf.reflection) return Qt.exit(18);
                if (Math.abs(current.scale - win.firstScale) > 0.005) return Qt.exit(19);
                win.click(center, 4, center.height / 2);
                if (DockService.launched !== "C") return Qt.exit(20);
                Appearance.reducedMotion = true;
                Appearance.spatialView = "perspective";
                if (M3Motion.projecting || M3Motion.projection !== 1 || current.scale !== 1 || shelf.reflection) return Qt.exit(21);
                Appearance.reducedMotion = false;
                win.move(tile, 26, 23);
                break;
            case 5:
                if (icon.inclination <= 0) return;
                if (icon.item.tilt.axis.y >= 0 || icon.item.visible || apps.selectedIndex !== 0) return Qt.exit(22);
                win.move(tile, tile.width - 25, 23);
                if (icon.item.tilt.axis.y <= 0) return Qt.exit(23);
                win.click(tile, tile.width - 22, 23);
                if (win.hits !== 1) return Qt.exit(24);
                // End before the asynchronous thumbnail capture completes.
                // A canceled drag cannot launch the app or leak its handoff.
                hand.mousePress(tile, 42, 42, Qt.LeftButton, Qt.NoModifier, 0);
                hand.mouseMove(tile, 76, 43, 0, Qt.LeftButton, Qt.NoModifier);
                hand.mouseMove(tile, 105, 42, 0, Qt.LeftButton, Qt.NoModifier);
                if (!LauncherState.externalDragActive || !find(tile, "holdsDrag", true) || icon.item) return Qt.exit(25);
                hand.mouseRelease(tile, 105, 42, Qt.LeftButton, Qt.NoModifier, 0);
                if (win.hits !== 1) return Qt.exit(35);
                win.move(wallTile, 26, 26);
                break;
            case 6:
                if (LauncherState.externalDragActive) return;
                if (preview.inclination <= 0) return;
                if (!preview.item.visible || !preview.intensity || wall.selectedIndex !== 1) return Qt.exit(26);
                win.click(wallTile, 18, 24);
                if (win.hits !== 2) return Qt.exit(27);
                wall.contentY = 12;
                if (preview.item) return Qt.exit(28);
                win.move(win.contentItem, 8, 8);
                break;
            case 7:
                if (icon.item || preview.item || dock.engagement > 0 || M3Motion.projecting || reel.moving) return;
                const side = reel.itemAtIndex(1);
                if (!side || !reel.currentItem || !side.inclination || Math.abs(reel.currentItem.inclination) > 0.1) return Qt.exit(29);
                reel.incrementCurrentIndex();
                break;
            case 8:
                if (reel.moving || Math.abs(reel.currentItem.inclination) > 0.1) return;
                if (reel.currentIndex !== 3) return Qt.exit(30);
                Appearance.lowPower = true;
                if (reel.itemAtIndex(2)?.inclination || M3Motion.spatialAmount || left.inclination || icon.item || preview.item) return Qt.exit(31);
                Appearance.lowPower = false;
                win.move(wall.itemAtIndex(0), 18, 34);
                break;
            case 9:
                const next = find(wall.itemAtIndex(0), "transforms");
                if (!next?.inclination) return;
                win.move(win.contentItem, 8, 8);
                if (!next.item) return Qt.exit(32);
                win.move(wall.itemAtIndex(0), 28, 34);
                if (!next.item) return Qt.exit(33);
                wall.visible = false;
                if (next.item) return Qt.exit(34);
                if (!find(row, "text", "apps")) return Qt.exit(36);
                win.click(row, 18, 18);
                if (win.hits !== 3 || LauncherState.externalDragActive) return Qt.exit(37);
                hand.mousePress(row, 20, 18, Qt.LeftButton, Qt.NoModifier, 0);
                hand.mouseMove(row, 58, 19, 0, Qt.LeftButton, Qt.NoModifier);
                hand.mouseMove(row, 92, 18, 0, Qt.LeftButton, Qt.NoModifier);
                if (!LauncherState.externalDragActive || !find(row, "holdsDrag", true)) return Qt.exit(38);
                hand.mouseRelease(row, 92, 18, Qt.LeftButton, Qt.NoModifier, 0);
                break;
            case 10:
                if (LauncherState.externalDragActive) return;
                if (win.hits !== 3) return Qt.exit(39);
                win.click(row, 200, 18);
                if (win.hits !== 4) return Qt.exit(40);
                DockService.launched = "";
                win.move(center, center.width / 2, center.height / 2);
                break;
            case 11:
                if (dock.engagement < 1) return;
                win.grab(center);
                break;
            case 12:
                if (longPress.running) return;
                const gain = current.scale;
                hand.mouseMove(center, center.width / 2 + 16, center.height / 2, 0, Qt.LeftButton, Qt.NoModifier);
                // Moving the artwork does not instantly flatten its neighbors.
                if (!dock.dragActive || !shelf.reflection || !left.inclination || !right.inclination) return Qt.exit(41);
                if (Math.abs(current.scale - gain) > 0.04) return Qt.exit(42);
                break;
            case 13:
                if (dock.engagement > 0) return;
                if (left.inclination || right.inclination || shelf.reflection) return Qt.exit(43);
                const target = find(dock, "appKey", "D");
                const pt = target.mapToItem(dock, target.width / 2, target.height / 2);
                hand.mouseMove(dock, pt.x, pt.y, 0, Qt.LeftButton, Qt.NoModifier);
                if (dock.dropTargetIndex !== 3) return Qt.exit(44);
                DockService.enableDragReorder = false;
                if (dock.dragActive || dock.requestDockShow || dock.pressTarget) return Qt.exit(45);
                hand.mouseRelease(dock, pt.x, pt.y, Qt.LeftButton, Qt.NoModifier, 0);
                if (DockService.reordered || DockService.launched) return Qt.exit(46);
                DockService.enableDragReorder = true;
                // ListView retains a nonzero origin after a leading item is removed.
                find(dock, "itemAtIndex").contentX = -64;
                break;
            case 14:
                win.grab(center);
                break;
            case 15:
                if (longPress.running) return;
                const drop = center.mapToItem(dock, center.width / 2 + center.slotPitch, center.height / 2);
                hand.mouseMove(dock, drop.x, drop.y, 0, Qt.LeftButton, Qt.NoModifier);
                if (!dock.dragActive || dock.dropTargetIndex !== 3) return Qt.exit(47);
                hand.mouseRelease(dock, drop.x, drop.y, Qt.LeftButton, Qt.NoModifier, 0);
                if (DockService.reordered !== "C:D" || DockService.launched || dock.dragItems) return Qt.exit(48);
                win.move(win.contentItem, 8, 8);
                break;
            case 16:
                if (dock.engagement > 0) return;
                if (dock.requestDockShow || dock.pressTarget || shelf.reflection) return Qt.exit(49);
                find(dock, "itemAtIndex").contentX = 0;
                dock.availableSpan = 228;
                break;
            case 17:
                const pager = find(dock, "pages");
                if (!pager || dock.width > dock.availableSpan || pager.count !== 3 || pager.index !== 0) return Qt.exit(50);
                const forward = find(pager, "forward", true);
                win.click(forward, forward.width / 2, forward.height / 2);
                if (pager.index !== 1 || !pager.turning || Math.abs(dock.pageTurn) > 0.25) return Qt.exit(51);
                break;
            case 18:
                if (dock.pageTurn > 0) sawTurn = true;
                if (!center || find(dock, "pages").turning) return;
                if (!sawTurn || dock.pageTurn !== 0) return Qt.exit(68);
                if (current.inclination !== 0) return Qt.exit(52);
                win.click(center, center.width / 2, center.height / 2);
                if (DockService.launched !== "C") return Qt.exit(53);
                const last = find(dock, "pages");
                last.step(1);
                if (last.index !== 2 || !last.turning || last.turn !== 0) return Qt.exit(54);
                Appearance.lowPower = true;
                if (last.turning || last.turn || dock.pageTurn || dock.engagement) return Qt.exit(55);
                break;
            case 19:
                const tail = find(dock, "appKey", "E");
                if (dock.pageItems.length !== 1 || dock.width > dock.availableSpan) return Qt.exit(56);
                if (!tail) return;
                win.click(tail, tail.width / 2, tail.height / 2);
                if (DockService.launched !== "E") return Qt.exit(57);
                Appearance.lowPower = false;
                tail.forceActiveFocus(Qt.TabFocusReason);
                hand.keyClick(Qt.Key_PageUp, Qt.NoModifier, 0);
                break;
            case 20:
                if (!center?.activeFocus) return;
                hand.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
                if (DockService.launched !== "C") return Qt.exit(61);
                hand.keyClick(Qt.Key_Left, Qt.NoModifier, 0);
                break;
            case 21:
                const held = find(dock, "appKey", "B");
                if (!held?.activeFocus) return;
                DockService.launched = DockService.reordered = "";
                win.grab(held);
                break;
            case 22:
            case 24:
                if (longPress.running) return;
                win.dragTo(find(find(dock, "pages"), "forward", true));
                if (!dock.dragActive || dock.visiting || dock.dropTargetIndex !== -1) return Qt.exit(62);
                break;
            case 23:
            case 25:
                const book = find(dock, "pages");
                const to = book.preview?.itemAtIndex(1);
                if (!to) return;
                if (to.appKey !== "D" || book.origin !== 0 || book.index !== 1 || dock.pressTarget?.appKey !== "B")
                    return Qt.exit(63);
                const end = win.dragTo(to);
                if (dock.dropTargetIndex !== 1 || DockService.reordered) return Qt.exit(64);
                if (win.step === 23) hand.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
                hand.mouseRelease(dock, end.x, end.y, Qt.LeftButton, Qt.NoModifier, 0);
                if (dock.dragActive || dock.pressTarget || book.preview || DockService.launched) return Qt.exit(65);
                if (win.step === 23) {
                    if (DockService.reordered || book.index !== 0) return Qt.exit(66);
                    win.grab(find(dock, "appKey", "B"));
                } else {
                    if (DockService.reordered !== "B:D") return Qt.exit(67);
                    dock.availableSpan = 640;
                }
                break;
            case 26:
                if (find(dock, "pages") || dock.overflow || dock.pageItems) return Qt.exit(58);
                if (!center) return;
                Qt.exit(0);
                return;
            }
            ++win.step;
        }
    }
    // Two real edge dwells use the platform's long-press interval.
    Timer { running: true; interval: 9000 + Qt.styleHints.mousePressAndHoldInterval; onTriggered: Qt.exit(80 + win.step) }
}
