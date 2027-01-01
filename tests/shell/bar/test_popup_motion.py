"""Exercise the four data widgets and the real popup reveal with a Qt window adapter."""

from __future__ import annotations

from pathlib import Path
import shutil
import subprocess
import unittest

from tests.shell.bar.test_bar_motion import bar_tree, run_bar_probe
from tests.shell.ui.test_m3e_controls import QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv


def popup_tree(home: Path) -> tuple[Path, Path]:
    imports, bar = bar_tree(home)

    def write(name, text):
        path = imports / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def register(name):
        path = imports / name
        _write_qmldir(path, name.replace("/", "."), list(path.glob("*.qml")))

    for branch, names in (
        ("common", ("StyledPopup", "StyledPopupValueRow", "ResourceCard", "ClippedProgressBar",
                    "StyledProgressBar", "GroupedList")),
        ("components", ("WavyLine",)),
        ("widgets", ("ClockWidget", "ClockWidgetPopup", "BatteryIndicator", "BatteryPopup",
                     "WeatherBar", "WeatherPopup", "WeatherCard", "NetworkSpeed", "NetworkSpeedPopup")),
    ):
        for name in names:
            filename = f"{branch}/{name}.qml"
            shutil.copyfile(SHELL_DIR / "plugins/bar" / filename, bar / filename)
        if branch != "widgets":
            register("qs/plugins/bar/" + branch)

    # Keep the real content, geometry, mask, timers and RevealContainer.
    # Only Wayland attached properties and the native surfaces are unavailable.
    shutil.copyfile(SHELL_DIR / "ui/m3/RevealContainer.qml", imports / "qs/ui/m3/RevealContainer.qml")
    shutil.copyfile(SHELL_DIR / "commons/DateFormat.js", imports / "qs/commons/DateFormat.js")
    # The action dispatcher is part of the click contract: "none" consumes
    # the event while "default" defers to the widget's own popup behavior.
    shutil.copyfile(SHELL_DIR / "services/BarClickActions.qml", imports / "qs/services/BarClickActions.qml")
    shutil.copyfile(SHELL_DIR / "plugins/bar/common/BarWidgetActions.qml", bar / "common/BarWidgetActions.qml")
    register("qs/ui/m3")
    path = bar / "common/StyledPopup.qml"
    source = path.read_text(encoding="utf-8").replace("root.hoverTarget.QsWindow.window", "root.hoverTarget.Window.window?.host")
    lines = (line for line in source.splitlines() if not line.strip().startswith(("WlrLayershell.", "exclusionMode:")))
    path.write_text("\n".join(lines), encoding="utf-8")
    write("Quickshell/Quickshell.qml", """pragma Singleton
import QtQuick
QtObject {
    property var screens: [{name:"fallback", width:1024, height:768}]
    property var popups: []
}""")
    write("Quickshell/LazyLoader.qml", """import QtQuick
import Quickshell
QtObject {
    id: loader
    property bool active
    property Component component
    property var item: null
    function sync() {
        if (active && !item)
            item = component.createObject(loader, {});
        else if (!active && item) {
            item.destroy();
            item = null;
        }
    }
    Component.onCompleted: Quickshell.popups.push(this)
    onActiveChanged: Qt.callLater(sync)
}""")
    write("Quickshell/Region.qml", "import QtQuick\nQtObject { property Item item }")
    write("Quickshell/PanelWindow.qml", """import QtQuick
QtObject {
    id: panel
    property var screen
    property color color
    property real exclusiveZone
    property real implicitWidth
    property real implicitHeight
    property bool visible: true
    property QtObject mask
    component Edges: QtObject { property real left; property real right; property real top; property real bottom }
    component Sides: QtObject { property bool left; property bool right; property bool top; property bool bottom }
    property Sides anchors: Sides {}
    property Edges margins: Edges {}
    default property alias data: surface.data
    readonly property Item content: Item {
        id: surface
        width: panel.implicitWidth
        height: panel.implicitHeight
    }
}""")
    register("Quickshell")
    write("qs/ui/StyledRectangularShadow.qml", "import QtQuick\nItem { property Item target }")
    shutil.copyfile(SHELL_DIR / "ui/PointerRelief.qml", imports / "qs/ui/PointerRelief.qml")
    register("qs/ui")
    write("Qt5Compat/GraphicalEffects/OpacityMask.qml", """import QtQuick
Item { property Item source; property Item maskSource; property bool invert }""")
    register("Qt5Compat/GraphicalEffects")
    for name, body in {
        "BarWidgetRegistry": "function isPluginWidget(id) { return false; }",
        "ActionGateway": """property string lastIntent: ""
            function executeIntent(intent) { lastIntent = intent.target; }""",
        "SystemIdentityService": """property string uptimeCompactText: "2d 14h"
            property bool consuming: false
            function setUptimeConsumer(id, active) { consuming = active; }""",
        "DateTime": 'property var currentDate: new Date(2026, 8, 21, 11, 59); property string time: "11:59 PM"',
        "I18nService": 'property string language: "zh_CN"',
        "SystemMonitorService": """property var network: ({uploadBytesPerSecond:9700, downloadBytesPerSecond:9842139,
            transmittedBytes:1010230, receivedBytes:1048576})
            function setConsumerModules(owner, modules) {}
            function clearConsumer(owner) {}""",
        "NetworkService": """property var activeNetwork: ({type:"wifi", deviceName:"wlp2s0", deviceAddress:"AA:BB:CC:DD:EE:FF",
            address:"2001:db8:0:0:8:800:200c:417a", gateway:"fe80::1"})
            property bool wifiConnected: true
            property string activeSsid: "<b>Wi-Fi</b> 0123456789 abcdefghijklmnopqrstuvwxyz"
            property int signalStrength: 80
            property string wifiMaterialSymbol: "wifi" """,
        "WeatherService": """property bool hasValidData: true
            property string locationName: "<b>Utrecht</b> 0123456789 abcdefghijklmnopqrstuvwxyz"
            property var dailyForecast: [{sunrise:1750000000, sunset:1750038000}]
            property var hourlyForecast: [{precipitationMm:2.1, precipitationProbability:80}]
            property string currentIconName: "sunny"
            property string currentWeatherText: "Sunny"
            property real currentTemperatureC: -12.4
            property real currentWindSpeedMs: 3.2
            property int currentRelativeHumidity: 54
            property real currentPressureHpa: 1010
            property real currentVisibilityM: 6890
            function allocateLeaseId(id) { return id; }
            function acquire(id) {}
            function release(id) {}""",
        "UiPreferences": "function weatherTemperature(c) { return c; }",
    }.items():
        path = imports / "qs/services" / (name + ".qml")
        source = (path.read_text(encoding="utf-8") if path.exists()
                  else "pragma Singleton\nimport QtQuick\nQtObject {\n}")
        path.write_text(source.rsplit("}", 1)[0] + "\n" + body + "\n}\n", encoding="utf-8")
    register("qs/services")
    return imports, bar


class BarPopupTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 runner unavailable")
    def test_click_hover_reopen_lock_and_scale(self):
        run_bar_probe(self, "BarPopupProbe.qml", popup_tree)

    @unittest.skipUnless(shutil.which("node"), "node unavailable")
    def test_default_and_explicit_none_round_trip_even_in_groups(self):
        with TempEnv() as env:
            paths = ("BarWidgetDefaults", "personalization/PersonalizationBarNormalize",
                     "personalization/PersonalizationBarLanes")
            for module, name in zip(("defaults", "normalize", "lanes"), paths):
                path = SHELL_DIR / "services" / (name + ".js")
                (env.home / (module + ".js")).write_text(
                    path.read_text(encoding="utf-8").removeprefix(".pragma library"), encoding="utf-8")
            script = env.home / "probe.js"
            script.write_text("""
const assert = require("node:assert/strict");
const vm = require("node:vm");
function load(name) {
    const scope = vm.createContext({});
    vm.runInContext(require("node:fs").readFileSync(name + ".js", "utf8"), scope);
    return scope;
}
const defaults = load("defaults"), normalize = load("normalize"), lanes = load("lanes");
const host = {
    normalizeSingleEntry:normalize.normalizeSingleEntry,
    serializeBarEntry:normalize.serializeBarEntry,
    forEachEntryRecursive:lanes.forEachEntryRecursive,
    withBarConfigForUid(uid, fn) { return fn(host.config); }
};
normalize.bind(host, {}, defaults, null);
lanes.bind(host, {}, defaults);
for (const id of ["clock", "battery", "networkSpeed", "weather"]) {
    const normalizeEntry = raw => host.normalizeSingleEntry(raw, "0", [], "A", "left", false);
    for (const grouped of [false, true]) {
        const entry = normalizeEntry(grouped ? {id:"capsuleGroup",members:[id]} : id);
        host.config = {lanes:{left:[entry]}};
        const leaf = e => grouped ? e.members[0] : e;
        const key = "clickAction", uid = leaf(entry).uid;
        assert.equal(defaults.option(id, leaf(entry), key), "default");
        assert.equal(lanes.setBarEntryOverride(uid, key, "none"), true);
        assert.equal(lanes.setBarEntryOverride(uid, key, "none"), false);
        const saved = JSON.parse(JSON.stringify(host.serializeBarEntry(entry)));
        assert.deepEqual(leaf(saved), {id, clickAction:"none"});
        assert.equal(defaults.option(id, leaf(normalizeEntry(saved)), key), "none");
        assert.equal(lanes.setBarEntryOverride(uid, key, "default"), true);
        assert.equal(leaf(host.serializeBarEntry(entry)), id);
        assert.equal(lanes.setBarEntryOverride(uid, key, "settings"), true);
        assert.equal(leaf(host.serializeBarEntry(entry)).clickAction, "settings");
        assert.equal(lanes.setBarEntryOverride(uid, key, undefined), true);
        assert.equal(leaf(host.serializeBarEntry(entry)), id);
    }
}
""", encoding="utf-8")
            args = ["node", str(script)]
            result = subprocess.run(args, cwd=env.home, capture_output=True, text=True, timeout=10)
            self.assertEqual(result.args, ["node", str(script)])
            self.assertEqual(result.returncode, 0, result.stderr)
