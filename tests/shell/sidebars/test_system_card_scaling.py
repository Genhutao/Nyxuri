"""Exercise system cards at their desktop catalog sizes with controlled readings."""
import os
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.shell.ui.test_m3e_controls import COMMONS_FILES, M3_FILES, QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv


def make_card_probe(home: Path) -> tuple[Path, Path]:
    imports = home / "imports"
    qs = imports / "qs"
    for name in ("commons/cards", "services/cards", "ui/shapes"):
        shutil.copytree(SHELL_DIR / name, qs / name)
    shutil.copytree(SHELL_DIR / "ui/shapes/M3Shapes", imports / "M3Shapes")
    for name in [
        *("commons/" + name for name in COMMONS_FILES),
        "commons/DateFormat.js", "commons/SystemFormat.js", "commons/i18n/Translations.js", "commons/SpatialScene.js",
        "commons/ColorUtils.qml",
        *("ui/" + name + ".qml" for name in ("SpatialCanvas", "StyledText", "MaterialSymbol", "MaterialShapeCanvas",
                                             "StyledListView", "StyledScrollBar", "SplitMenuButton",
                                             "WheelScrollController")),
        *("ui/m3/" + name for name in M3_FILES),
    ]:
        (qs / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(SHELL_DIR / name, qs / name)

    def write(name, body, *, singleton=False):
        path = imports / (name + ".qml")
        path.parent.mkdir(parents=True, exist_ok=True)
        if singleton:
            body = "pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}"
        path.write_text(body + "\n", encoding="utf-8")

    def service(name, body):
        write("qs/services/" + name, body, singleton=True)

    write("Quickshell/Singleton", "import QtQuick\nQtObject {}")
    write("Qt5Compat/GraphicalEffects/OpacityMask",
          "import QtQuick\nItem { property var maskSource; property var source }")
    write("qs/ui/PopupToolTip", """import QtQuick
Item { property bool extraVisibleCondition; property int textFormat; property string text }""")
    write("qs/commons/i18n/I18n", "function tr(key) { return key; }", singleton=True)
    service("I18nService", 'property string language: "en_US"')
    service("TimeService", "property double now: new Date(2026, 8, 30, 23, 58, 20).getTime()")
    service("UiPreferences", """
        property bool useTwelveHourClock: false
        property string sidebarClockStyle: "digital"
        property string sidebarSpatialShape: "trefoil"
        property bool sidebarSpatialMarks: true
        property bool sidebarCookieConstantlyRotate: false
        property string sidebarCookieDateStyle: "bubble"
        property string sidebarCookieDialStyle: "dots"
        property string sidebarCookieHourHandStyle: "hide"
        property string sidebarCookieMinuteHandStyle: "hide"
        property string sidebarCookieSecondHandStyle: "hide"
        property bool sidebarCookieHourMarks: true
        property bool sidebarCookieTimeIndicators: true
        property int sidebarCookieSides: 12
        property string systemMonitorDiskDevice: ""
        property string storageCapacityDiskDevice: "follow-io"
        property string systemMonitorNetworkInterface: "all"
        function systemTemperature(v) { return v; }
        function weatherTemperature(v) { return v; }
        function shortTime(d) { return "23:58"; }
        function setSystemMonitorDiskDevice(d) { systemMonitorDiskDevice=d; }
        function setSystemMonitorNetworkInterface(n) { systemMonitorNetworkInterface=n; }
    """)
    service("PowerService", """
        property bool present: true
        property real percentage: 1
        property bool full: true
        property bool charging: false
        property bool discharging: false
        property bool powerConnected: true
        property real changeRate: 125.68
        property real healthPercentage: 100
        property real timeToEmpty: 57320
        property real timeToFull: 4300
    """)
    service("WeatherService", """
        property bool hasValidData: true
        property real currentTemperatureC: -123
        property string currentIconName: "thunderstorm"
        property string currentWeatherText: "Thunderstorm"
        function allocateLeaseId(name) { return name; }
        function acquire(name) {}
        function release(name) {}
    """)
    service("BlurService", "function solidBackgroundColor(c) { return c; }")
    service("NetworkService", """
        property bool wifiConnected: true
        property real signalStrength: 100
        function wifiStrengthIcon(value) { return "wifi"; }
    """)
    service("SystemIdentityService", "property int physicalCoreCount: 32; property int logicalCpuCount: 64")
    service("NetworkInterfaceHistoryService", "property var downloadHistories: ({}); property var uploadHistories: ({})")
    service("PopupInputRegionService", "")
    service("SystemMonitorService", """
        property int sourceIntervalMs: 1000
        property int intervalMs: 1000
        property var cpu: ({usagePercent:100,temperatureCelsius:100,frequencyCurrentMHz:5240,powerWatts:134})
        property var selectedGpu: ({name:"A very long graphics adapter name",temperatureCelsius:111,utilizationPercent:100})
        property string selectedGpuId: "gpu0"
        property var memory: ({usagePercent:100, usedBytes:34359738368, totalBytes:34359738368})
        property var network: ({downloadBytesPerSecond:1039201388,uploadBytesPerSecond:1240465456,
            defaultInterface:"long_interface_0123456789",interfaces:[{name:"long_interface_0123456789"}]})
        property var disks: [{device:"/dev/mapper/very-long-volume-name",readBytesPerSecond:1024642,
            writeBytesPerSecond:1023405611,usagePercent:100,usedBytes:1099511627776,totalBytes:1099511627776}]
        property var cpuHistory: [19,9,60,40,59,20,45,5,10,80,60,100]
        property var gpuHistory: [80,30,33,90,99,20,5,23,47,48,56,100]
        property var networkDownloadHistory: cpuHistory
        property var networkUploadHistory: gpuHistory
        property var diskReadHistories: ({"/dev/mapper/very-long-volume-name":cpuHistory})
        property var diskWriteHistories: ({"/dev/mapper/very-long-volume-name":gpuHistory})
    """)
    for name in ("Quickshell", "Qt5Compat/GraphicalEffects", "qs/commons", "qs/commons/i18n", "qs/ui", "qs/ui/m3",
                 "qs/commons/cards", "qs/services", "qs/services/cards"):
        folder = imports / name
        _write_qmldir(folder, name.replace("/", "."), list(folder.glob("*.qml")))

    probe = home / "Probe.qml"
    probe.write_text("""import QtQuick
import qs.commons
import qs.services
import qs.services.cards
import "imports/qs/commons/cards/SystemCardGeometry.js" as Geometry

Window {
    id: root
    property real sizeFactor: 1
    width: Geometry.widthForSpan(5)*sizeFactor+24
    height: Geometry.heightForSpan(5)*sizeFactor+24
    visible: true
    color: Appearance.m3colors.m3surface
    readonly property var cells: [["time",0,0],["weather",2,0],["battery",4,0],["cpu",0,2],["gpu",0,3],
        ["network",2,2],["storage",2,3],["memoryUsed",0,4],["wifi",1,4],["storageCapacity",2,4],["calendar",3,4]]
    Repeater {
        id: cards
        model: root.cells
        delegate: SystemCardContent {
            required property var modelData
            tileId: modelData[0]
            active: tileId!=="time" && tileId!=="calendar"
            x: 12+modelData[1]*(Geometry.baseCellWidth+Geometry.cellGap)*root.sizeFactor
            y: 12+modelData[2]*(Geometry.baseCellHeight+Geometry.cellGap)*root.sizeFactor
            width: Math.round(Geometry.widthFor(tileId)*root.sizeFactor)
            height: Math.round(Geometry.heightFor(tileId)*root.sizeFactor)
        }
    }
    function content(i) {
        return cards.itemAt(i).children.find(child => child.item)?.item;
    }
    function configure(factor,font,density,twelve,missing) {
        Appearance.reducedMotion=true;
        Appearance.densityScale=density;
        Appearance.uiFontScale=font;
        sizeFactor=factor;
        UiPreferences.useTwelveHourClock=twelve;
        PowerService.present=!missing;
        WeatherService.hasValidData=!missing;
        NetworkService.wifiConnected=!missing;
        content(0).currentTime=new Date(2026,8,30,23,58);
        content(10).currentDate=new Date(2026,8,30);
    }
    function labels(tile) {
        const output=[];
        function scan(item) {
            if (!item.visible) return;
            if (item.text !== undefined && item.font !== undefined && item.contentWidth !== undefined) {
                const r=item.mapToItem(tile,0,0,item.width,item.height);
                output.push({text:item.text,icon:item.iconSize!==undefined,
                    x:r.x,y:r.y,w:r.width,h:r.height,
                    cw:item.contentWidth,ch:item.contentHeight,truncated:item.truncated});
            }
            for (const child of item.children) scan(child);
        }
        scan(tile);
        return output;
    }
    function scene() {
        return cells.map((cell,i)=>({name:cell[0],w:cards.itemAt(i).width,h:cards.itemAt(i).height,
            rows:labels(cards.itemAt(i))}));
    }
    function overlaps(a,b) {
        return Math.min(a.x+a.w,b.x+b.w)-Math.max(a.x,b.x)>2
            && Math.min(a.y+a.h,b.y+b.h)-Math.max(a.y,b.y)>2;
    }
    function contained(r,w,h) {
        return r.x>=-1 && r.y>=-1 && r.x+r.w<=w+1 && r.y+r.h<=h+1 && r.w>0 && r.h>0;
    }
    function check() {
        const tiles=scene();
        const clock=content(0);
        function findDigits(item) {
            if (item.equalColumnWidth!==undefined) return item;
            for (const child of item.children) {
                const result=findDigits(child);
                if (result) return result;
            }
            return null;
        }
        const glyphs=findDigits(clock);
        if (!glyphs) return 1;
        // Text items contain the font's bearings. The clock deliberately
        // positions the visible glyphs by their tight bounds instead.
        const rect=glyphs.mapToItem(clock,0,0,glyphs.width,glyphs.height);
        const date=tiles[0].rows.find(row => row.text===clock.dateText);
        if (!date || !contained(date,clock.width,clock.height) || rect.x<-1 || rect.y<-1
            || rect.x+rect.width>clock.width+1 || rect.y+rect.height>date.y+1) return 2;
        for (let i=1; i<tiles.length; ++i) {
            const tile=tiles[i], labels=tile.rows.filter(row => !row.icon);
            if (!labels.length) return 3;
            for (const row of labels) {
                if (!contained(row,tile.w,tile.h)) {
                    console.error("outside",tile.name,JSON.stringify(row));
                    return 4;
                }
                if (row.truncated && (row.text==="100%" || row.text==="-123°" || row.text.endsWith("/s"))) return 5;
                for (const other of tile.rows) {
                    // Battery uses two exactly aligned copies above and below its fill.
                    if (other.text===row.text && Math.abs(other.y-row.y)<1) continue;
                    if (overlaps(row,other)) {
                        console.error("overlap",tile.name,JSON.stringify(row),JSON.stringify(other));
                        return 6;
                    }
                }
            }
        }
        for (const i of [3,4,7,9])
            if (!tiles[i].rows.some(row=>row.text==="100%" && !row.truncated)) return 7;
        if (PowerService.present && !tiles[2].rows.some(row=>row.text==="100%")) return 8;
        if (!PowerService.present && (content(2).displayLevel!==0 || content(8).displayLevel!==0)) return 9;
        for (const i of [7,8,9]) {
            const tile=content(i);
            if (ColorUtils.contrastRatio(tile.ink,tile.shapeColor)<4.45
                || ColorUtils.contrastRatio(tile.ink,tile.visibleLiquid)<4.45) return 10;
        }
        return 0;
    }
    Timer {
        property int step: 0
        readonly property var settings: [[1,1,1,false,false],[1,1.5,1.25,true,false],
            [0.75,1.5,1.25,false,false],[0.75,1.5,0.75,true,false],[0.75,1.5,1.25,false,true]]
        interval: 75; running: true; repeat: true
        onTriggered: {
            if (step>0) {
                const failure=root.check();
                if (failure) {
                    console.error("geometry case",step,"failure",failure);
                    Qt.exit(failure);
                    return;
                }
            }
            if (step===settings.length) {
                Qt.exit(0);
                return;
            }
            const row=settings[step++];
            root.configure(row[0],row[1],row[2],row[3],row[4]);
        }
    }
    Timer { interval: 6000; running: true; onTriggered: Qt.exit(99) }
}
""", encoding="utf-8")
    return imports, probe


class SystemCardScalingTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
    def test_narrow_large_type_and_missing_readings(self):
        with TempEnv() as env:
            imports, probe = make_card_probe(env.home)
            command = [str(QML_RUNNER), "-I", str(imports), str(probe)]
            result = subprocess.run(
                command, cwd=env.home, capture_output=True, text=True, encoding="utf-8", timeout=20,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                     "QT_QUICK_CONTROLS_STYLE": "Basic", "QML_DISABLE_DISK_CACHE": "1"},
            )
            self.assertEqual(result.args, command)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for warning in ("TypeError", "ReferenceError", "Binding loop", "Cannot assign", "Unable to assign",
                        "Detected recursive rearrange"):
            self.assertNotIn(warning, output)
