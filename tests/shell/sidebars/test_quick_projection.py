"""Real quick-settings header, M3 input and projection with in-memory services."""
import os
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.shell._battery import install_battery
from tests.shell.ui.test_m3e_controls import COMMONS_FILES, M3_FILES, QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv


def make_projection_probe(home: Path, *, details=False) -> tuple[Path, Path]:
    imports = home / "imports"
    qs = imports / "qs"
    controls = "plugins/sidebars/quicksettings"
    for name in [
        *("commons/" + name for name in COMMONS_FILES), "commons/SidebarPolicy.js",
        *("ui/m3/" + name for name in M3_FILES),
        *("ui/" + name + ".qml" for name in ("MaterialSymbol", "MaterialShapeCanvas",
                                             "StyledFlickable", "WheelScrollController", "StyledScrollBar")),
        "ui/StyledText.qml", "ui/InlineStatusBanner.qml",
        *("plugins/sidebars/common/" + name + ".qml" for name in
          ("SidebarFlickable", "WidgetPanel", "SectionLabel", "SegmentedGroup", "SettingsRow")),
        controls + "/IdleContent.qml",
        controls + "/QuickSettings.qml", controls + "/ProjectionButton.qml",
    ]:
        (qs / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(SHELL_DIR / name, qs / name)
    shutil.copytree(SHELL_DIR / "ui/shapes", qs / "ui/shapes")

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
    write("qs/ui/PopupToolTip",
          "import QtQuick\nItem { property bool extraVisibleCondition; property int textFormat; property string text }")
    write("qs/commons/i18n/I18n", "function tr(key) { return key; }", singleton=True)
    service("WidgetState", """
        property string view: "settings"
        property bool opened: true
        function isSidebarOpen(role) { return opened; }
        function sidebarView(role) { return view; }
        function closeAllPopups() {}
        function setSidebarView(role,next) { view=next; }
        function setSidebarOpen(role,open) { opened=open; }
    """)
    service("DisplayColor", "function setConsumer(id, enabled) {}")
    service("ActionGateway", """
        property var powerHost: null
        property int settings: 0
        property int session: 0
        function requestSettingsOpen() { ++settings; }
        function requestSessionOpen(screen) { ++session; }
    """)
    install_battery(imports)
    service("IdleInhibitorService", "property bool isInhibited: false")
    service("ConfigService", """property bool loading: false
        property bool degraded: false
        property bool promotePending: false""")
    service("PersonalizationConfig", """
        property bool ready: true
        property bool keepSidebarsLoaded: false
        property bool shellBlurEnabled: true
        property bool sidebarBlurEnabled: true
        property bool sidebarMediaCardCompact: false
        property real sidebarWidth: 420
        property real sidebarOpacity: 1
        property real shellBackgroundOpacity: 1
        function sidebarSide(role) { return "right"; }
        property string shellSpatialView: "perspective"
        property var writes: []
        function setValue(key, value, persist) {
            writes.push([key,value,persist]);
            if (key==="shellSpatialView") shellSpatialView=value;
        }
    """)
    write("qs/" + controls + "/QuickToggleConfig", "property bool storeReady: true", singleton=True)
    write("qs/" + controls + "/AndroidQuickPanel", """import QtQuick
Loader {
    signal subViewRequested(string view, bool openSidebar)
    property bool editMode: false
    property bool canUndo: true
    function undo() {}
    function reset() {}
    sourceComponent: Item { implicitHeight: 120 }
}""")
    write("qs/" + controls + "/QuickSliders", """import QtQuick
Item {
    property var screen
    property bool foreground
    signal subViewRequested(string view, bool openSidebar)
    implicitHeight: 100
}""")
    if details:
        for name in (
            "ui/DepthTransition.qml", "ui/PageDepth.qml", "ui/PageSlice.qml", "ui/TransitionBlur.qml",
            "ui/StyledRectangularShadow.qml", "ui/PointerRelief.qml", "ui/m3/RevealContainer.qml",
            "plugins/sidebars/common/FloatingCardSurface.qml", "plugins/sidebars/common/SidebarGrip.qml",
            "plugins/sidebars/common/VolumeSlider.qml", controls + "/QuickSettingsLayout.js",
            controls + "/QuickSettingsSidebar.qml", controls + "/QuickDetailHost.qml", controls + "/AudioContent.qml",
        ):
            shutil.copyfile(SHELL_DIR / name, qs / name)
        write("qs/ui/ThemeIcon", "import QtQuick\nImage { property string iconSource }")
        service("MediaService", "property bool active: false")
        service("ScreenBarLayout", "function reservation(screen, edge) { return 0; }")
        service("VolumeService", """
            property bool ready: true
            property bool outputAvailable: true
            property string sinkName: "Speakers"
            property string lastError: ""
            property real sinkVolume: 0.6
            property bool sinkMuted: false
            property var sink: null
            property var outputDevices: []
            property var playbackStreams: []
            function nodeIconName(node) { return "volume_up"; }
            function nodeSupportingText(node) { return ""; }
            function setSinkVolume(level) { sinkVolume=level; }
        """)
        write("qs/" + controls + "/MediaPlayerCard", """import QtQuick
Item { property bool activeTracking; property bool expanded; property real cardRadius }""")
        for cls in ("Network", "Bluetooth", "Microphone", "NightMode"):
            write("qs/" + controls + "/" + cls + "Content", """import QtQuick
Item {
    property string roleId
    property real outerPadding
    property bool foreground
    property bool displayActive
    property real desiredContentHeight: 280
}""")
        write("qs/" + controls + "/AndroidQuickPanel", """import QtQuick
import qs.ui.m3 as M3
Loader {
    id: tiles
    signal subViewRequested(string view, bool openSidebar)
    property bool editMode: false
    property bool canUndo: false
    sourceComponent: Row {
        M3.Button { text: "Output"; onClicked: tiles.subViewRequested("audio", false) }
        M3.Button { text: "Power"; onClicked: tiles.subViewRequested("idle", false) }
    }
}""")
    for name in ("Quickshell", "Qt5Compat/GraphicalEffects", "qs/commons", "qs/commons/i18n",
                 "qs/ui", "qs/ui/m3", "qs/services", "qs/" + controls):
        folder = imports / name
        _write_qmldir(folder, name.replace("/", "."), list(folder.glob("*.qml")))

    probe = home / "Probe.qml"
    if details:
        shutil.copyfile(Path(__file__).with_name("QuickDetailProbe.qml"), probe)
        return imports, probe
    probe.write_text("""import QtQuick
import QtTest
import Quickshell.Services.UPower
import qs.commons
import qs.services
import qs.plugins.sidebars.quicksettings

Window {
    id: root
    width: 420; height: 330; visible: true
    color: M3Tokens.color.m3surfaceContainerLow
    TestEvent { id: hand }
    QuickSettings { id: panel; anchors.fill: parent; foreground: true }
    Loader {
        id: idle
        active: false
        anchors.fill: parent
        sourceComponent: IdleContent { foreground: true }
    }
    function findChild(item, predicate) {
        if (predicate(item)) return item;
        for (const child of item.children) {
            const hit=findChild(child,predicate);
            if (hit) return hit;
        }
        return null;
    }
    function checkBattery() {
        const device=UPower.displayDevice;
        const badge=findChild(header(),item=>item.text==="100%");
        const row=findChild(idle.item,item=>item.iconName==="battery_charging_full");
        if (!badge || !row || row.title!=="100%" || row.supportingText!=="Charging") return 21;
        device.state=UPowerDeviceState.Discharging;
        UPower.onBattery=true;
        for (const [fraction,text,low,critical] of [
            [0.62,"62%",false,false],[0.2,"20%",true,false],[0.1,"10%",true,true],[0,"0%",true,true],
            [NaN,"—",false,false],[-1,"—",false,false],[1.1,"—",false,false],[Infinity,"—",false,false],
            [0.204,"20%",false,false],[1,"100%",false,false]]) {
            device.percentage=fraction;
            if (badge.text!==text || row.title!==(text==="—"?"Unavailable":text)) return 22;
            if (Battery.isLowAndNotCharging!==low || Battery.isCriticalAndNotCharging!==critical) return 23;
            if (row.supportingText!==(low?"Low battery":"On battery")) return 24;
        }
        device.percentage=0;
        UPower.onBattery=false;
        if (row.supportingText!=="Plugged in" || row.iconName==="battery_alert") return 25;
        device.state=UPowerDeviceState.Charging;
        if (Battery.isCriticalAndNotCharging || Battery.isLowAndNotCharging || row.supportingText!=="Charging") return 26;
        device.state=UPowerDeviceState.FullyCharged;
        if (row.supportingText!=="Fully charged") return 27;
        device.isPresent=false;
        if (badge.visible || row.visible || Battery.hasPercentage || Battery.isLowAndNotCharging) return 28;
        device.ready=false;
        device.isPresent=true;
        if (badge.visible || row.visible || Battery.available) return 29;
        device.percentage=0.8354;
        device.ready=true;
        if (!badge.visible || !row.visible || badge.text!=="84%" || row.title!=="84%") return 30;
        return 0;
    }
    Connections {
        target: PersonalizationConfig
        function onShellSpatialViewChanged() {
            Appearance.spatialView=PersonalizationConfig.shellSpatialView;
        }
    }
    readonly property var cases: [[420,1,1,true],[272,1.5,1.25,true],
        [272,1.5,0.75,true],[272,1.5,0.89,false],[360,1.5,1,false],[560,1,1,true]]
    property int step: 0
    function header() { return panel.children.find(child=>child.stacked!==undefined); }
    function action() { return header().children.find(child=>child.currentLabel!==undefined); }
    function cube() {
        for (const row of action().children)
            for (const child of row.children)
                if (child.yaw!==undefined && child.vertex!==undefined) return child;
        return null;
    }
    function actions() {
        const row=header().children.find(child=>child.children.some(c=>c.icon==="edit" || c.icon==="check"));
        return [action(),...Array.from(row.children).filter(child=>child.visible)];
    }
    function bounds() {
        return actions().map(item=>{
            const dx=Math.max(0,(M3Tokens.size.touchTarget-item.width)/2);
            const dy=Math.max(0,(M3Tokens.size.touchTarget-item.height)/2);
            const p=item.mapToItem(panel,-dx,-dy);
            return {x:p.x,y:p.y,w:item.width+dx*2,h:item.height+dy*2};
        });
    }
    function configure(base,font,density,battery) {
        Appearance.densityScale=density;
        Appearance.uiFontScale=font;
        UPower.displayDevice.isPresent=battery;
        root.width=Math.round(base*density);
    }
    function checkLayout() {
        const boxes=bounds();
        if (boxes.length!==4 || panel.chromeHeight>=height) return 1;
        for (let i=0;i<boxes.length;i++) {
            const b=boxes[i];
            if (b.x<-1 || b.y<-1 || b.x+b.w>width+1 || b.y+b.h>panel.chromeHeight+1) return 2;
            if (i>0 && b.x<boxes[i-1].x+boxes[i-1].w-0.01) return 3;
        }
        return 0;
    }
    function check() {
        const button=action(), art=cube(), store=PersonalizationConfig;
        const n=step++;
        if (n===0) {
            Appearance.reducedMotion=true;
            return -1;
        }
        if (n<=cases.length+1) {
            const result=checkLayout();
            if (result) {
                console.error("header",n,"width",width,"height",panel.chromeHeight,JSON.stringify(bounds()));
                return result;
            }
            if (n<=cases.length) {
                const row=cases[n-1];
                configure(row[0],row[1],row[2],row[3]);
                return -1;
            }
        }
        switch(n-cases.length) {
        case 1:
            if (!button.checked || !art || art.angle!==1 || art.a.x===art.f.x) return 4;
            panel.forceActiveFocus(Qt.OtherFocusReason);
            hand.keyClick(Qt.Key_Tab,Qt.NoModifier,0);
            if (!button.activeFocus) return 5;
            hand.keyClick(Qt.Key_Space,Qt.NoModifier,0);
            break;
        case 2:
            if (button.checked || art.angle!==0 || art.a.x!==art.f.x || art.a.y!==art.f.y
                || JSON.stringify(store.writes)!=='[["shellSpatialView","flat",true]]') return 6;
            ConfigService.degraded=true;
            if (button.enabled || button.activeFocusOnTab || button.actionLabel!=="Currently unavailable") return 11;
            hand.mouseClick(button,button.width/2,button.height/2,Qt.LeftButton,Qt.NoModifier,0);
            ConfigService.degraded=false;
            ConfigService.loading=true;
            button._activate();
            ConfigService.loading=false;
            ConfigService.promotePending=true;
            button._activate();
            ConfigService.promotePending=false;
            store.ready=false;
            button._activate();
            store.ready=true;
            if (store.writes.length!==1) return 7;
            hand.mouseClick(button,button.width/2,button.height/2,Qt.LeftButton,Qt.NoModifier,0);
            break;
        case 3:
            if (store.writes.length!==2 || !button.checked || art.angle!==1
                || JSON.stringify(store.writes[1])!=='["shellSpatialView","perspective",true]') return 8;
            store.shellSpatialView="flat";
            panel.editMode=true;
            break;
        case 4:
            if (button.checked || art.angle!==0 || store.writes.length!==2 || checkLayout()!==0) return 9;
            panel.editMode=false;
            panel.foreground=false;
            button._activate();
            if (store.writes.length!==2 || ActionGateway.settings!==0 || ActionGateway.session!==0) return 10;
            WidgetState.view="network";
            if (!button.enabled) return 12;
            const seq=hand.touchEvent(button);
            seq.press(0,button,button.width/2,button.height/2); seq.commit();
            seq.release(0,button,button.width/2,button.height/2); seq.commit();
            break;
        case 5:
            if (!button.checked || store.writes.length!==3 || art.angle!==1) return 13;
            panel.enabled=false;
            button._activate();
            if (button.enabled || store.writes.length!==3) return 14;
            idle.active=true;
            break;
        case 6:
            return root.checkBattery();
        }
        return -1;
    }
    Timer {
        interval: 60; running: true; repeat: true
        onTriggered: {
            const result=root.check();
            if (result>=0) Qt.exit(result);
        }
    }
    Timer { interval: 5000; running: true; onTriggered: Qt.exit(99) }
}
""", encoding="utf-8")
    return imports, probe


@unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
class QuickProjectionTest(unittest.TestCase):
    def run_probe(self, *, details=False):
        with TempEnv() as env:
            imports, probe = make_projection_probe(env.home, details=details)
            command = [str(QML_RUNNER), "-I", str(imports), str(probe)]
            result = subprocess.run(
                command, cwd=env.home, capture_output=True, text=True, encoding="utf-8", timeout=15,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                     "QT_QUICK_CONTROLS_STYLE": "Basic", "QML_DISABLE_DISK_CACHE": "1"},
            )
            self.assertEqual(result.args, command)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for warning in ("TypeError", "ReferenceError", "Binding loop", "Cannot assign", "Unable to assign",
                        "Detected recursive rearrange", "Cannot set activeFocusOnTab"):
            self.assertNotIn(warning, output)

    def test_header_geometry_projection_and_single_write(self):
        self.run_probe()

    def test_detail_motion_navigation_focus_and_release(self):
        self.run_probe(details=True)
