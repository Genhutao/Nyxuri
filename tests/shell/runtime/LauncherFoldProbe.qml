import QtQuick
import QtTest
import qs.commons
import qs.services
import "launcher"
import "launcher/views"

Window {
    id: win
    width: 840
    height: 296
    visible: true
    property bool backingWindowVisible: true
    color: M3Tokens.color.m3surface
    property bool opened: false
    property string query: ""
    property int hits: 0
    property int step: 0
    property real captionY: 0
    property real titleY: 0
    property real highAngle: 0
    property real highDepth: 0
    readonly property var entries: ["terminal", "folder_open", "headphones", "settings", "photo_library",
        "calendar_month", "mail", "timer", "code"].map((symbol, i) => ({
            title: ["Terminal", "Files", "Music", "Settings", "Photos", "Calendar", "Mail", "Clock", "Editor"][i],
            appObject: {id: i === 3 ? "org.nyxuri.Settings" : symbol, symbol: symbol},
            symbol: i === 3 || i === 4 ? "" : symbol
        }))

    TestEvent { id: hand }
    SpotlightStyle { id: look }
    ResultArrival {
        id: gridEntry
        route: win.opened ? "app-grid" : ""
        hasResults: true
        query: win.query
    }
    ResultArrival {
        id: listEntry
        route: win.opened ? "apps" : ""
        hasResults: true
        query: win.query
    }
    AppGridView {
        id: grid
        x: 16; y: 16; width: 452; height: 2 * cellHeight
        results: win.entries
        selectedIndex: 0
        style: look
        arrival: gridEntry
        onSelectionRequested: idx => grid.selectedIndex = idx
        onActivationRequested: idx => ++win.hits
    }
    CaelestiaResultList {
        id: list
        x: 496; y: 16; width: 328; height: 4 * (look.resultRowHeight + look.resultRowSpacing)
        results: win.entries
        selectedIndex: 0
        style: look
        arrival: listEntry
        onSelectionRequested: idx => list.selectedIndex = idx
        onActivationRequested: idx => ++win.hits
    }
    // The production panel keeps the inactive layout bound to the same
    // selected index and entrance. Neither hidden sibling may settle it.
    CaelestiaResultList {
        visible: false
        results: []
        selectedIndex: grid.selectedIndex
        style: look
        arrival: gridEntry
    }
    AppGridView {
        visible: false
        results: []
        selectedIndex: list.selectedIndex
        style: look
        arrival: listEntry
    }

    Component.onCompleted: {
        Appearance.detailMotion = "expressive";
        Appearance.motionSpeedScale = 0.35;
        IconThemeService.available = {photo_library:"data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="};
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
    function reopen() {
        win.opened = false;
        win.query = "";
        win.opened = true;
    }
    function pitch(icon) {
        return find(icon, "hinge")?.hinge.angle ?? 0;
    }
    function thickness(icon) {
        const plate = find(icon, "hinge");
        if (!plate) return 0;
        const side = plate.children[0];
        return side.mapToItem(win.contentItem, 0, side.height).y - side.mapToItem(win.contentItem, 0, 0).y;
    }
    function flat(icon) {
        return icon.artworkScale === 1 && icon.faceTransform.length === 0 && !find(icon, "hinge");
    }

    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            const tile = grid.itemAtIndex(0);
            const row = find(list, "titleText", "Terminal");
            const icon = find(tile, "artworkScale");
            const badge = find(row, "artworkScale");
            if (!icon || !badge) return;
            const caption = find(tile, "text", "Terminal");
            const title = find(row, "text", "Terminal");
            const y = caption.mapToItem(win.contentItem, 0, 0).y;
            const label = title.mapToItem(win.contentItem, 0, 0).y;
            if (win.step > 0 && win.step < 3 && (Math.abs(y - win.captionY) > 0.01 || Math.abs(label - win.titleY) > 0.01))
                return Qt.exit(10);
            switch (win.step) {
            case 0:
                const art = find(grid.itemAtIndex(4), "hasArtwork", true);
                if (!art) return;
                if (!win.flat(icon) || !win.flat(badge)) return Qt.exit(11);
                win.captionY = y;
                win.titleY = label;
                win.reopen();
                win.highAngle = win.pitch(icon);
                win.highDepth = win.thickness(icon);
                if (win.highAngle < 50 || win.pitch(badge) < 50 || win.highDepth < 4 || win.thickness(badge) < 3)
                    return Qt.exit(12);
                if (win.pitch(grid.itemAtIndex(3)) < 50 || !find(grid.itemAtIndex(3), "text", "settings"))
                    return Qt.exit(13);
                if (art.transform.length !== 1 || art.transform[0].angle !== win.highAngle) return Qt.exit(28);
                // Selecting another app by hover must not cut short the
                // landing. The title's full width is also selectable.
                const second = grid.itemAtIndex(1);
                const fileRow = find(list, "titleText", "Files");
                hand.mouseMove(second, second.width / 2, second.height / 2, 0, Qt.NoButton, Qt.NoModifier);
                hand.mouseMove(fileRow, fileRow.width / 2, fileRow.height / 2, 0, Qt.NoButton, Qt.NoModifier);
                if (grid.selectedIndex !== 1 || list.selectedIndex !== 1) return Qt.exit(29);
                if (win.pitch(icon) !== win.highAngle || win.pitch(badge) !== win.highAngle) return Qt.exit(30);
                break;
            case 1:
                if (win.pitch(icon) > win.highAngle * 0.75) return;
                if (win.pitch(icon) < 2 || win.thickness(icon) >= win.highDepth || win.thickness(icon) <= 0)
                    return Qt.exit(14);
                if (win.pitch(grid.itemAtIndex(3)) < win.pitch(icon)) return Qt.exit(15);
                break;
            case 2:
                if (gridEntry.running || listEntry.running) return;
                if (!win.flat(icon) || !win.flat(badge)) return Qt.exit(16);
                win.reopen();
                win.query = "f";
                if (gridEntry.running || listEntry.running || !win.flat(icon) || !win.flat(badge)) return Qt.exit(17);
                win.reopen();
                grid.contentY = 18;
                find(list, "contentY").contentY = 16;
                if (!win.flat(icon) || !win.flat(badge)) return Qt.exit(18);
                grid.contentY = 0;
                find(list, "contentY").contentY = 0;
                break;
            case 3:
                win.reopen();
                if (!win.pitch(icon) || !win.pitch(badge)) return Qt.exit(19);
                hand.mouseClick(tile, tile.width / 2, tile.height / 2, Qt.LeftButton, Qt.NoModifier, 0);
                hand.mouseClick(row, row.width / 2, row.height / 2, Qt.LeftButton, Qt.NoModifier, 0);
                if (win.hits !== 2 || !win.flat(icon) || !win.flat(badge)) return Qt.exit(20);
                win.reopen();
                grid.selectedIndex = 1;
                list.selectedIndex = 1;
                if (!win.flat(icon) || !win.flat(badge)) return Qt.exit(21);
                for (const key of ["lowPower", "reducedMotion", "detailMotion"]) {
                    win.reopen();
                    if (!win.pitch(icon) || !win.pitch(badge)) return Qt.exit(22);
                    Appearance[key] = key === "detailMotion" ? "off" : true;
                    if (!win.flat(icon) || !win.flat(badge)) return Qt.exit(23);
                    win.reopen();
                    if (gridEntry.running || listEntry.running || !win.flat(icon) || !win.flat(badge)) return Qt.exit(24);
                    Appearance[key] = key === "detailMotion" ? "expressive" : false;
                }
                Appearance.detailMotion = "subtle";
                win.reopen();
                if (win.pitch(icon) < 35 || win.pitch(icon) >= win.highAngle) return Qt.exit(25);
                Appearance.spatialView = "flat";
                break;
            case 4:
                if (M3Motion.projecting) return;
                win.reopen();
                if (!win.flat(icon) || !win.flat(badge) || listEntry.slide(0) >= 0) return Qt.exit(26);
                Appearance.spatialView = "perspective";
                break;
            case 5:
                if (M3Motion.projecting) return;
                win.reopen();
                win.opened = false;
                if (!win.flat(icon) || !win.flat(badge)) return Qt.exit(27);
                return Qt.exit(0);
            }
            win.step++;
        }
    }
    Timer { running: true; interval: 12000; onTriggered: Qt.exit(80 + win.step) }
}
