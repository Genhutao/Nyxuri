import QtQuick
import QtTest
import Quickshell
import Quickshell.Services.UPower
import qs.commons
import qs.services
import "widgets"

Window {
    id: win
    width: 720
    height: 520
    visible: true
    property int outputWidth: 960
    property string edge: "top"
    property bool hoverOpens: false
    property real magnification: 1
    readonly property bool rail: edge === "left" || edge === "right"
    readonly property var host: ({screen:{name: "target", width:outputWidth, height:650}, margins:{left:23, top:12}})
    readonly property var axes: ({position: edge, edgeMargin:4, hoverPopouts:hoverOpens, hoverPopoutDelay:10,
            thickness:36, height:36, fontScale:magnification, iconScale:magnification})
    readonly property var controls: [clock, battery, weather, net]

    ClockWidget { id: clock; x: 360; y: 178; widgetBar: win }
    BatteryIndicator { id: battery; x: 222; y: 74; widgetBar: win; vertical: win.rail }
    WeatherBar { id: weather; x: 370; y: 70; widgetBar: win }
    NetworkSpeed { id: net; x: 518; y: 62; widgetBar: win; vertical: win.rail }
    TestEvent { id: hand }

    function popup(widget) {
        return Quickshell.popups.find(p => p.hoverTarget === widget || p.hoverTarget?.parent === widget);
    }
    function tap(widget) {
        hand.mouseClick(widget, Math.floor(widget.width / 2), Math.floor(widget.height / 2), Qt.LeftButton, Qt.NoModifier, 0);
    }
    function move(widget, x, y) {
        hand.mouseMove(widget, x, y, 0, Qt.NoButton, Qt.NoModifier);
    }
    function ready(p) {
        return p.wantOpen && p.active && p.item && p.item.mask.item && p.item.screen.name === "target"
            && p.item.implicitHeight > 50 && p.item.implicitWidth > 100
            && p.contentItem.width === p.bodyWidth && p.bodyWidth <= p.maxBodyWidth + 1
            && p.item.implicitWidth <= win.outputWidth - (win.rail ? p.barThickness : 0);
    }
    function shut(p) {
        return !p.wantOpen && !p.active && !p.item && !p._keepMounted && !p.clickOutsideBackdrop.visible;
    }
    function field(node, label) {
        if (node?.label === label && "hasValue" in node)
            return node;
        for (const child of node?.children ?? []) {
            const match = field(child, label);
            if (match) return match;
        }
        return null;
    }
    Timer {
        interval: 80
        repeat: true
        running: true
        property int step: 0
        property int frames: 0
        onTriggered: {
            ++step;
            const p = win.popup(clock);
            switch (step) {
            case 1:
                UPower.displayDevice.percentage = 0.8354;
                if (battery.displayText !== "84" || battery.isLow || battery.powerText !== "24 W") return Qt.exit(70);
                UPower.displayDevice.percentage = NaN;
                UPower.displayDevice.changeRate = NaN;
                if (battery.displayText !== "—" || battery.isLow || battery.powerText !== "") return Qt.exit(71);
                UPower.displayDevice.percentage = 0;
                if (battery.displayText !== "0" || !battery.isLow) return Qt.exit(72);
                UPower.displayDevice.percentage = 0.8354;
                UPower.displayDevice.changeRate = 24.1;
                if (win.controls.some(widget => !win.popup(widget) || !win.shut(win.popup(widget)))) return Qt.exit(11);
                if (clock.longDate !== "9月21日周一" || clock.railWeekday !== "周一") return Qt.exit(60);
                I18nService.language = "zh_TW";
                if (clock.longDate !== "9月21日週一" || clock.railWeekday !== "週一") return Qt.exit(61);
                I18nService.language = "en_US";
                if (clock.longDate !== "Monday, 21/09" || clock.railWeekday !== "Mon") return Qt.exit(62);
                clock.widgetEntry = {overrides:{dateFormat:"yyyy/MM/dd", format:"yyyy-MM-dd"}};
                I18nService.language = "zh_CN";
                if (clock.longDate !== "2026/09/21" || clock.formattedCustom !== "2026-09-21") return Qt.exit(63);
                for (const widget of win.controls) {
                    widget.widgetEntry = {overrides:{clickAction:"none"}};
                    win.tap(widget);
                    if (!win.shut(win.popup(widget))) return Qt.exit(64);
                    widget.widgetEntry = null;
                }
                clock.widgetEntry = {overrides:{clickAction:"settings"}};
                win.tap(clock);
                if (p.pinnedOpen || p.wantOpen || ActionGateway.lastIntent !== "settings") return Qt.exit(65);
                clock.widgetEntry = null;
                win.tap(clock);
                break;
            case 2:
                if (!win.ready(p) || !p.pinnedOpen || !p.clickOutsideBackdrop.visible || !SystemIdentityService.consuming) return Qt.exit(12);
                if (Math.abs(p.item.margins.left - (23 + clock.x + (clock.width - p.item.implicitWidth) / 2)) > 1) return Qt.exit(13);
                if (p.item.margins.top !== 40 || p.clickOutsideBackdrop.screen.name !== "target") return Qt.exit(14);
                p.requestClose();
                if (p.wantOpen || p.clickOutsideBackdrop.visible || p.item?.mask.item) return Qt.exit(15);
                win.tap(clock);
                break;
            case 3:
                if (!win.ready(p) || !p.pinnedOpen) return Qt.exit(16);
                win.tap(clock);
                if (p.wantOpen) return Qt.exit(17);
                win.edge = "bottom";
                Appearance.uiFontScale = 1.5;
                win.magnification = 1.3;
                win.outputWidth = 440;
                for (let widget of win.controls)
                    win.tap(widget);
                break;
            case 4:
                for (let i = 0; i < win.controls.length; i++) {
                    const item = win.popup(win.controls[i]);
                    if (!win.ready(item) || item.textScale !== 1.65 || item.item.margins.bottom !== 40) return Qt.exit(20 + i);
                    if (item.item.margins.left < 0 || item.item.margins.left + item.item.implicitWidth > win.outputWidth) return Qt.exit(24 + i);
                }
                win.edge = "right";
                break;
            case 5:
                for (let i = 0; i < win.controls.length; i++) {
                    const widget = win.controls[i];
                    const item = win.popup(widget);
                    if (!win.ready(item) || item.item.margins.right !== 40 || widget.width > 36.1) return Qt.exit(30 + i);
                    if (item.item.margins.top < 0 || item.item.margins.top + item.item.implicitHeight > win.host.screen.height) return Qt.exit(54 + i);
                }
                if (!win.field(win.popup(net).contentItem, "Local IP")?.stacked) return Qt.exit(35);
                NetworkService.activeNetwork = {type:"wifi", deviceName:"wlp2s0"};
                win.edge = "left";
                break;
            case 6:
                if (!win.ready(p) || p.item.margins.left !== 40 || p.item.margins.right !== 0) return Qt.exit(40);
                const address = win.field(win.popup(net).contentItem, "Local IP");
                if (!address || address.hasValue || address.parent.parent.visible) return Qt.exit(36);
                GlobalStates.screenLocked = true;
                if (win.controls.some(w => win.popup(w).wantOpen)) return Qt.exit(41);
                break;
            case 7:
                if (win.controls.some(w => !win.shut(win.popup(w)))) {
                    if (++frames > 20) return Qt.exit(42);
                    --step;
                    break;
                }
                if (SystemIdentityService.consuming) return Qt.exit(43);
                win.tap(clock);
                if (p.wantOpen) return Qt.exit(44);
                GlobalStates.screenLocked = false;
                Appearance.animationsEnabled = false;
                win.edge = "top";
                win.hoverOpens = true;
                win.move(clock, 4, 5);
                break;
            case 8:
                win.tap(clock);
                if (!win.ready(p) || p.pinnedOpen || p.clickOutsideBackdrop.visible) return Qt.exit(45);
                p.popupHovered = true;
                win.move(win.contentItem, 1, 1);
                break;
            case 9:
                if (!p.wantOpen || p.hoverCloseTimer.running) return Qt.exit(46);
                p.popupHovered = false;
                break;
            case 10:
                if (!p.wantOpen || !p.hoverCloseTimer.running) return Qt.exit(47);
                win.hoverOpens = false;
                break;
            case 11:
                if (!win.shut(p)) {
                    if (++frames > 28) return Qt.exit(48);
                    --step;
                    break;
                }
                win.tap(clock);
                p.requestClose();
                break;
            case 12:
                if (!win.shut(p)) return Qt.exit(49);
                win.tap(clock);
                break;
            case 13:
                if (!win.ready(p)) return Qt.exit(50);
                win.hoverOpens = true;
                if (p.pinnedOpen) return Qt.exit(51);
                Qt.quit();
                break;
            }
        }
    }
    Timer { running: true; interval: 9000; onTriggered: Qt.exit(99) }
}
