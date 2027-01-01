import QtQuick
import QtTest
import qs.commons
import qs.services
import Quickshell.Services.Mpris
import "widgets"

Window {
    id: win
    width: 640
    height: 440
    visible: true
    property string mode: "bar"
    property bool rail: false
    property bool mustShow: true
    property bool autoHideEnabled: true
    property var axes: ({position: rail ? "right" : "bottom", fontScale: 1, iconScale: 1})
    TestEvent { id: hand }
    MprisPlayer {
        id: first
        trackArtUrl: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
    }
    MprisPlayer { id: second; trackTitle: "Replacement"; position: 12 }
    Media {
        id: row
        widgetBar: win
        widgetEntry: ({overrides:{popupMode:win.mode, showProgressRing:true, showControls:true, scrollAction:"volume"}})
        x: 32
        y: 32
    }
    Component.onCompleted: MediaService.barActive = first

    function find(node, key, value) {
        if (node && key in node && (value === undefined || node[key] === value))
            return node;
        for (let child of node?.children ?? []) {
            const item = find(child, key, value);
            if (item)
                return item;
        }
        return null;
    }
    function click(item, button) {
        hand.mouseClick(item, item.width/2, item.height/2, button, Qt.NoModifier, 0);
    }
    Timer {
        repeat: true
        running: true
        interval: 80
        property int step: 0
        property int before: 0
        property int attempts: 0
        onTriggered: {
            ++step;
            const card = find(row, "trackKey");
            const seek = find(card, "interrupted");
            const cover = find(card, "transforms");
            switch (step) {
            case 1:
                if (!row.presented || !row.visible || card || row.width < 1 || row.height < 1) return Qt.exit(10);
                const skip = find(row, "icon", "skip_next");
                if (!skip) return Qt.exit(11);
                const base = skip.motionGlyph.transform.length;
                hand.mouseMove(skip, 4, 5, 0, Qt.NoButton, Qt.NoModifier);
                if (!skip.contactArea.containsMouse || skip.motionGlyph.transform.length <= base) return Qt.exit(36);
                Appearance.lowPower = true;
                if (skip.motionGlyph.transform.length !== base || skip.motionGlyph.scale !== 1) return Qt.exit(37);
                Appearance.lowPower = false;
                click(skip, Qt.LeftButton);
                if (first.skips !== 1) return Qt.exit(12);
                click(skip, Qt.RightButton);
                if (first.skips || first.plays || row.barMediaPopupVisible) return Qt.exit(13);
                click(find(row, "icon", "pause"), Qt.LeftButton);
                if (first.plays !== 1 || first.isPlaying) return Qt.exit(14);
                hand.mouseClick(row, 4, 12, Qt.MiddleButton, Qt.NoModifier, 0);
                if (!first.isPlaying || first.plays !== 2) return Qt.exit(15);
                hand.mouseClick(row, 4, 12, Qt.LeftButton, Qt.NoModifier, 0);
                if (!row.barMediaPopupVisible) return Qt.exit(16);
                break;
            case 2:
                if (!card || !card.presented || card.height < 100 || card.width < 220 || !seek?.enabled) return Qt.exit(17);
                if (!cover?.permitted && ++attempts < 15) {
                    --step;
                    break;
                }
                if (!cover?.permitted || cover.item) return Qt.exit(32);
                hand.mouseMove(cover.parent.parent, 10, 12, 0, Qt.NoButton, Qt.NoModifier);
                break;
            case 3:
                if (!cover?.item || cover.inclination <= 0 || cover.item.tilt.axis.y >= 0) return Qt.exit(33);
                hand.mouseMove(cover.parent.parent, cover.width - 10, 12, 0, Qt.NoButton, Qt.NoModifier);
                if (cover.item.tilt.axis.y <= 0 || cover.inclination > cover.maximum) return Qt.exit(34);
                Appearance.lowPower = true;
                if (cover.item || cover.inclination || !seek.enabled) return Qt.exit(35);
                Appearance.lowPower = false;
                if (card.formatTime(125) !== "2:05") return Qt.exit(18);
                click(find(card, "icon", "skip_next"), Qt.LeftButton);
                if (first.skips !== 1) return Qt.exit(19);
                hand.mousePress(seek, seek.width*0.25, seek.height/2, Qt.LeftButton, Qt.NoModifier, 0);
                if (!seek.pressed || first.position !== 35) return Qt.exit(20);
                hand.mouseRelease(seek, seek.width*0.75, seek.height/2, Qt.LeftButton, Qt.NoModifier, 0);
                if (first.position < 260 || first.position > 280) return Qt.exit(21);
                hand.mousePress(seek, 12, 12, Qt.LeftButton, Qt.NoModifier, 0);
                MediaService.barActive = second;
                hand.mouseRelease(seek, 42, 12, Qt.LeftButton, Qt.NoModifier, 0);
                if (second.position !== 12 || card.player !== second) return Qt.exit(22);
                second.canSeek = false;
                if (seek.enabled) return Qt.exit(23);
                second.canSeek = true;
                hand.mousePress(seek, 12, 12, Qt.LeftButton, Qt.NoModifier, 0);
                ++second.uniqueId;
                hand.mouseRelease(seek, 42, 12, Qt.LeftButton, Qt.NoModifier, 0);
                if (second.position !== 12) return Qt.exit(24);
                for (let i = 0; i < 20; ++i) second.trackTitle = "New <b>title</b> " + i;
                const label = find(card, "text", second.trackTitle);
                if (!label || label.textFormat !== Text.PlainText) return Qt.exit(25);
                second.length = 0;
                if (seek.visible) return Qt.exit(26);
                win.axes = {position:"left", fontScale:1.8, iconScale:1.7};
                break;
            case 4:
                if (!row.vertical || !card || card.height < 100 || !card.timeline && seek.visible) return Qt.exit(27);
                GlobalStates.screenLocked = true;
                if (row.presented || row.barMediaPopupVisible || row.popupProgress) return Qt.exit(28);
                GlobalStates.screenLocked = false;
                win.mode = "dock";
                row.toggleMediaSurface();
                if (ActionGateway.sidebarToggles !== 1 || row.barMediaPopupVisible) return Qt.exit(29);
                before = second.positionEvents;
                win.mustShow = false;
                break;
            case 18:
                if (card || row.presented || second.positionEvents !== before) return Qt.exit(30);
                win.mustShow = true;
                win.mode = "bar";
                row.toggleMediaSurface();
                MediaService.barActive = null;
                if (row.visible || row.barMediaPopupVisible) return Qt.exit(31);
                Qt.exit(0);
                break;
            }
        }
    }
    Timer { running: true; interval: 8000; onTriggered: Qt.exit(99) }
}
