"""Drive the actual island producer, layout, feedback and dismissal in plain Qt."""

from __future__ import annotations

import os
from pathlib import Path
import shutil
import subprocess
import unittest

from tests.shell._battery import install_battery
from tests.shell.ui.test_m3e_controls import COMMONS_FILES, QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv

BAR = SHELL_DIR / "plugins/bar"


def island_tree(home: Path) -> tuple[Path, Path]:
    imports = home / "imports"
    bar = imports / "qs/plugins/bar"

    def write(name, text):
        path = imports / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def singleton(name, body):
        write(name + ".qml", "pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}\n")

    def register(name):
        path = imports / name
        _write_qmldir(path, name.replace("/", "."), list(path.glob("*.qml")))

    for branch, files in (
        ("commons", COMMONS_FILES),
        ("ui", ("MaterialSymbol.qml", "MaterialShapeCanvas.qml", "StyledText.qml", "BoundaryFeedback.qml")),
        ("ui/m3", ("EffectsAnim.qml", "SpatialAnim.qml", "Label.qml")),
        ("services", ("BarDefaults.js", "BarWidgetDefaults.js")),
        ("plugins/bar/common", ("BarStyle.js", "BarScale.qml", "BarMotion.qml")),
        ("plugins/bar/components", ("MaterialShapeWrappedMaterialSymbol.qml", "Revealer.qml")),
        ("plugins/bar/island", ("IslandModel.js", "IslandFaceLoader.qml", "DiIdle.qml", "DiOsd.qml", "OsdLevel.qml")),
    ):
        dest = imports / "qs" / branch
        dest.mkdir(parents=True, exist_ok=True)
        for name in files:
            shutil.copyfile(SHELL_DIR / branch / name, dest / name)
        if branch != "plugins/bar/island":
            register("qs/" + branch)
    shutil.copytree(SHELL_DIR / "ui/shapes", imports / "qs/ui/shapes")
    shutil.copytree(SHELL_DIR / "ui/shapes/M3Shapes", imports / "M3Shapes")
    register("M3Shapes")
    write("Quickshell/Singleton.qml", "import QtQuick\nQtObject {}\n")
    singleton("Quickshell/Quickshell", "property var screens: [null]")
    register("Quickshell")
    for branch in ("Quickshell/Wayland", "Quickshell/Services/Mpris"):
        write(branch + "/Placeholder.qml", "import QtQuick\nQtObject {}\n")
        register(branch)
    write("Qt5Compat/GraphicalEffects/OpacityMask.qml", "import QtQuick\nShaderEffect { property var maskSource }\n")
    register("Qt5Compat/GraphicalEffects")
    singleton("qs/commons/i18n/I18n", "function tr(text) { return text; }")
    register("qs/commons/i18n")

    # Substitute the unavailable Quickshell attached window. Allow the
    # probe to exercise the normally read-only global motion gate.
    appearance = imports / "qs/commons/Appearance.qml"
    appearance.write_text(appearance.read_text(encoding="utf-8").replace(
        "readonly property bool animationsEnabled:", "property bool animationsEnabled:"
    ), encoding="utf-8")
    source = (BAR / "island/DynamicIsland.qml").read_text(encoding="utf-8")
    source = source.replace("root.QsWindow.window?.screen", "null").replace("root.QsWindow.window", "root.Window.window")
    write("qs/plugins/bar/island/DynamicIsland.qml", source)
    gate = bar / "common/BarMotion.qml"
    gate.write_text(gate.read_text(encoding="utf-8").replace("item.QsWindow.window", "item.Window.window"), encoding="utf-8")
    for face in ("DiLyrics", "DiNotifs", "DiTimers", "DiRecording"):
        write(f"qs/plugins/bar/island/{face}.qml", "import QtQuick\nItem { required property Item di }")
    write("qs/plugins/bar/island/clock/ClockContent.qml", """import QtQuick
Item {
    property string edge
    property real crossSize
    property color surfaceColor
    implicitWidth: 62
    implicitHeight: 18
}""")
    for service, body in {
        "GlobalStates": 'property bool screenLocked: false; property string osdKind: ""; property bool barCenterOnly: false',
        "ActionGateway": """property Item islandHost
            function registerHost(key, item, owner) { islandHost = item; }
            function unregisterHost(key, item, owner) {
                if (islandHost !== item) return false;
                islandHost = null;
                return true;
            }""",
        "VolumeService": """property real sinkVolume: 0.3
            property bool sinkMuted: false
            property bool sourceMuted: false
            property var sink: ({audio:{}})
            function toggleSinkMute() { sinkMuted = !sinkMuted; }""",
        "BrightnessService": """property real brightnessValue: 0.6
            signal brightnessChanged()
            function getMonitorForScreen(screen) { return null; }""",
        "KeyboardIndicators": """property bool popupActive: true
            property int popupSequence: 0
            property string popupKind: "layout"
            property string popupText: "ABC"
            property string popupMaterialIcon: "keyboard" """,
        "KeyboardLayoutService": 'function codeFor(name) { return name === "English (US)" ? "us" : name; }',
        "PersonalizationConfig": """property var barAxes: ({position:"top", iconScale:1, fontScale:1})
            function resolvedBarHeight(axes) { return axes.height || 36; }
            function resolvedVerticalBarWidth(axes) { return axes.thickness || 36; }
            function resolvedBarSurfaceColor(c, axes) { return c; }
            function activeBarConfig() { return {lanes:{}}; }""",
        "MediaService": "property var barActive: null",
        "TimerState": "property bool hasActiveTimer: false",
        "NotificationService": "property var popupList: []",
        "RecordingService": "property bool isActive: false",
        "AudioRecordingService": "property bool isActive: false",
        "CompositorDriver": "property bool screencastActive: false",
        "NetworkService": "property bool connected: true",
    }.items():
        singleton("qs/services/" + service, body)
    install_battery(imports)
    register("qs/services")
    return imports, bar / "island"


PROBE = """import QtQuick
import Quickshell.Services.UPower
import qs.commons
import qs.services
import "../components"

Window {
    id: win
    width: 400
    height: 240
    visible: true
    property bool autoHideEnabled: false
    property bool mustShow: false
    property bool hideHold: false
    property real barVisualOpacity: 1
    DynamicIsland {
        id: island
        anchors.centerIn: parent
    }
    Loader {
        id: secondBar
        active: false
        sourceComponent: DynamicIsland {}
    }
    Revealer {
        id: status
        Item { implicitWidth: 16; implicitHeight: 18 }
    }

    function descendant(node, key) {
        if (node && key in node)
            return node;
        for (let item of node?.children ?? []) {
            const found = descendant(item, key);
            if (found)
                return found;
        }
        return null;
    }
    function face() { return descendant(island, "faceKey"); }
    function meter() { return descendant(island, "ink"); }

    Timer {
        interval: 100
        running: true
        repeat: true
        property int step: 0
        onTriggered: {
            ++step;
            if (step === 1) {
                if (!island._osdReady || island.activeContentId !== "idle") { Qt.exit(10); return; }
                UPower.displayDevice.state = UPowerDeviceState.Discharging;
                UPower.onBattery = true;
                UPower.displayDevice.percentage = NaN;
                if (island.batteryAlertActive || island.batteryIcon() !== "battery_android_question") return Qt.exit(37);
                UPower.displayDevice.percentage = 0;
                if (!island.batteryAlertActive || island.batteryAlertKind !== "critical") return Qt.exit(38);
                UPower.displayDevice.percentage = NaN;
                if (island.batteryAlertActive) return Qt.exit(39);
                VolumeService.sinkVolume = 0.1;
                if (face().item.valueText !== "10" || meter().value !== 0.1) { Qt.exit(11); return; }
                VolumeService.sinkVolume = 1;
                if (meter().value !== 1 || face().item.boundary !== 1) { Qt.exit(12); return; }
                Appearance.reducedMotion = true;
                if (meter().ink !== 1 || face().item.tilt || face().shift || face().opacity !== 1
                        || island.implicitWidth !== 132 || face().width !== 132) { Qt.exit(13); return; }
                status.reveal = true;
                if (status.implicitWidth !== 16 || status.opacity !== 1) { Qt.exit(14); return; }
                status.vertical = true;
                status.reveal = false;
                if (status.implicitHeight || status.visible) { Qt.exit(15); return; }
                PersonalizationConfig.barAxes = {position:"left", thickness:28, fontScale:2, iconScale:2};
                BrightnessService.brightnessValue = 0.34;
                BrightnessService.brightnessChanged();
            } else if (step === 2) {
                if (island.implicitWidth !== 28 || island.implicitHeight !== 76 || face().item.valueText !== "34"
                        || !meter().visible || meter().ink !== 0.34) { Qt.exit(16); return; }
                face().item.toggleMute();
                if (VolumeService.sinkMuted) { Qt.exit(17); return; }
                ++KeyboardIndicators.popupSequence;
                if (meter().visible || face().item.valueText !== "ABC") { Qt.exit(18); return; }
                KeyboardIndicators.popupText = "English (US)";
                if (face().item.displayText !== "us") { Qt.exit(37); return; }
                KeyboardIndicators.popupKind = "caps";
                if (face().item.displayText !== "On") { Qt.exit(38); return; }
                KeyboardIndicators.popupKind = "layout";
                KeyboardIndicators.popupText = "ABC";
                Appearance.reducedMotion = false;
                VolumeService.sinkVolume = 0.85;
                face().item.toggleMute();
                if (!VolumeService.sinkMuted) { Qt.exit(19); return; }
                GlobalStates.screenLocked = true;
                face().item.toggleMute();
                if (!VolumeService.sinkMuted || face().animated || face().shift) { Qt.exit(20); return; }
                win.autoHideEnabled = true;
                GlobalStates.screenLocked = false;
                if (face().animated) { Qt.exit(21); return; }
                win.mustShow = true;
                if (!face().animated) { Qt.exit(22); return; }
                Appearance.detailMotion = "off";
                PersonalizationConfig.barAxes = {position:"bottom", height:32};
                VolumeService.sinkVolume = 0;
            } else if (step === 3) {
                if (face().animated || meter().ink !== 0 || island.implicitWidth !== 132
                        || island.implicitHeight !== 24 || face().item.tilt) { Qt.exit(23); return; }
                Appearance.detailMotion = "expressive";
                VolumeService.sinkMuted = false;
                for (let n = 0; n < 30; ++n) {
                    VolumeService.sinkVolume = n / 30;
                    BrightnessService.brightnessChanged();
                    ++KeyboardIndicators.popupSequence;
                }
                VolumeService.sinkVolume = 0.66;
                if (face().item.valueText !== "66" || meter().value !== 0.66) { Qt.exit(24); return; }
            } else if (step === 4) {
                const live = face().shift;
                const alpha = face().opacity;
                NotificationService.popupList = [{}];
                if (island.activeContentId !== "notification") { Qt.exit(25); return; }
                if (Math.abs(face().shift - live) > 0.001 || Math.abs(face().opacity - alpha) > 0.001)
                    return Qt.exit(40);
                VolumeService.sinkVolume = 0.2;
                NotificationService.popupList = [];
                if (face().item.valueText !== "20") { Qt.exit(26); return; }
            } else if (step === 5) {
                VolumeService.sinkVolume = 0.91;
                status.reveal = true;
            } else if (step === 6) {
                GlobalStates.screenLocked = true;
                if (status.implicitHeight !== 18 || status.opacity !== 1) { Qt.exit(30); return; }
                GlobalStates.screenLocked = false;
                status.reveal = false;
                VolumeService.sinkVolume = 0.73;
            } else if (step === 9) {
                if (meter().ink !== 0.73 || status.implicitHeight < 0) { Qt.exit(31); return; }
                secondBar.active = true;
            } else if (step === 10) {
                if (island._osdReady || !secondBar.item._osdReady) { Qt.exit(32); return; }
                ++KeyboardIndicators.popupSequence;
                if (island.osdRetreatDuration !== 0 || secondBar.item.osdRetreatDuration <= 0
                         || face().item.valueText !== "ABC") { Qt.exit(33); return; }
                VolumeService.sinkVolume = 0.51;
                if (face().item.valueText !== "51") { Qt.exit(34); return; }
                secondBar.active = false;
            } else if (step === 11) {
                if (ActionGateway.islandHost !== island || !island._osdReady) { Qt.exit(35); return; }
                VolumeService.sinkVolume = 0.39;
                if (face().item.valueText !== "39") { Qt.exit(36); return; }
                running = false;
                watchExit.running = true;
            }
        }
    }
    Timer {
        id: watchExit
        interval: 16
        repeat: true
        property bool interrupted: false
        onTriggered: {
            if (!interrupted && face().retiring) {
                interrupted = true;
                const before = face().opacity;
                VolumeService.sinkVolume = 0.7;
                if (face().retiring || Math.abs(face().opacity - before) > 0.001 || face().item.valueText !== "70") {
                    Qt.exit(27); return;
                }
                Appearance.animationsEnabled = false;
                VolumeService.sinkVolume = 0.5;
                if (face().animated || face().opacity !== 1 || face().shift || meter().ink !== 0.5) { Qt.exit(28); return; }
            } else if (island.activeContentId === "idle") {
                Qt.exit(interrupted && !face().retiring && !meter() && face().opacity === 1 ? 0 : 29);
            }
        }
    }
    Timer { running: true; interval: 7000; onTriggered: Qt.exit(99) }
}
"""


class IslandMotionTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 runner unavailable")
    def test_interruptible_osd_and_rail_geometry(self):
        with TempEnv() as env:
            imports, folder = island_tree(env.home)
            probe = folder / "Probe.qml"
            probe.write_text(PROBE, encoding="utf-8")
            args = [str(QML_RUNNER), "-I", str(imports), str(probe)]
            result = subprocess.run(
                args, env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software"},
                cwd=env.home, timeout=15, text=True, capture_output=True,
            )
            self.assertEqual(result.args, [str(QML_RUNNER), "-I", str(imports), str(probe)])
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for message in ("ReferenceError", "Binding loop", "TypeError", "Cannot assign", "Unable to assign"):
            self.assertNotIn(message, output)
