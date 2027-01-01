"""Real Qt rendering and desktop placement of the opt-in spatial clock."""
import os
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.shell._config_js import run_config_js
from tests.shell.sidebars.test_sidebars_m3 import _fn_source
from tests.shell.ui.test_m3e_controls import COMMONS_FILES, QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv


def make_clock_probe(home: Path) -> tuple[Path, Path]:
    imports = home / "imports"
    qs = imports / "qs"
    svc = qs / "services"
    for src in [
        *("commons/" + name for name in COMMONS_FILES),
        "commons/DateFormat.js", "commons/SpatialScene.js", "ui/SpatialCanvas.qml",
        "services/SystemCardService.qml", "services/cards/SystemClockCard.qml",
        "services/cards/SpatialClockFace.qml",
        *("ui/m3/" + name + ".qml" for name in ("Label", "Surface", "Elevation", "ColorAnim", "SpatialAnim")),
        *("commons/cards/SystemCard" + name + ".js" for name in
          ("Catalog", "Geometry", "State", "Placement", "Grid", "GridLayout")),
    ]:
        (qs / src).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(SHELL_DIR / src, qs / src)

    def singleton(dest, body):
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text("pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}\n", encoding="utf-8")

    qu = imports / "Quickshell"
    qu.mkdir()
    (qu / "Singleton.qml").write_text("import QtQuick\nQtObject { default property list<QtObject> data }", encoding="utf-8")
    singleton(qs / "commons/i18n/I18n.qml", "function tr(key) { return key; }")
    singleton(svc / "I18nService.qml", 'property string language: "zh_CN"')
    singleton(svc / "TimeService.qml", "property double now: new Date(2026, 11, 30, 23, 59, 20).getTime()")
    singleton(svc / "SystemMonitorService.qml", "function setConsumerModules(k, v) {} function clearConsumer(k) {}")
    singleton(svc / "BlurService.qml", "function solidBackgroundColor(c) { return c; }")
    (svc / "cards/SidebarCookieClock.qml").write_text(
        "import QtQuick\nItem { property date currentTime: new Date(); property bool active: false }", encoding="utf-8"
    )
    methods = ("shortTime", "allowedValue", "setSidebarClockStyle", "setSidebarSpatialShape", "setSidebarSpatialMarks")
    singleton(svc / "UiPreferences.qml", """
        id: root
        property bool preferencesReady: false
        property bool useTwelveHourClock: false
        property string sidebarClockStyle: "digital"
        property string sidebarSpatialShape: "trefoil"
        property bool sidebarSpatialMarks: true
        property var systemCards: ({})
        property var drawerGridLayout: []
        property int layoutWrites: 0
        function save() {}
        function setCardLayouts(cards, layout) {
            systemCards = cards;
            drawerGridLayout = layout;
            ++layoutWrites;
        }
    """ + "\n".join(_fn_source(SHELL_DIR / "services/UiPreferences.qml", name) for name in methods))
    for folder in (qu, qs / "commons", qs / "commons/i18n", qs / "ui", qs / "ui/m3", svc, svc / "cards"):
        name = ".".join(folder.relative_to(imports).parts)
        _write_qmldir(folder, name, list(folder.glob("*.qml")))

    probe = home / "Probe.qml"
    probe.write_text("""import QtQuick
import qs.commons
import qs.services
import qs.services.cards
Window {
    id: root
    width: 312
    height: 328
    visible: true
    SystemClockCard { id: clock; anchors.fill: parent }

    function face() {
        return clock.children.find(child => child.item && child.item.accessibleText)?.item;
    }
    function checkPlacement() {
        const host = SystemCardService;
        if (host.setDesktopVisible("time", true, "A")) return 1;
        UiPreferences.preferencesReady = true;
        if (host.desktopCardIds.length || host.setDesktopVisible("unknown", true)) return 2;
        host.setCardEnabled("time", false);
        const before = UiPreferences.layoutWrites;
        if (!host.setDesktopVisible("time", true, "A") || UiPreferences.layoutWrites !== before + 1) return 3;
        if (host.desktopCardIds.join(",") !== "time" || host.card("time").screenName !== "A") return 4;
        if (!host.setDesktopScreenPosition("time", 0.18, 0.35, false)) return 5;
        if (!host.setDesktopVisible("time", false) || host.desktopCardIds.length) return 6;
        if (!host.setDesktopVisible("time", true, "B") || host.setDesktopVisible("time", true, "B")) return 7;
        const state = host.card("time");
        if (state.screenName !== "A" || state.desktop.screen.xNorm !== 0.18 || state.desktop.screen.yNorm !== 0.35) return 8;
        if (host.desktopIdsForScreen("B", ["B"]).join(",") !== "time") return 9;
        return 0;
    }
    Timer {
        property int step: 0
        property int layouts: 0
        running: true
        repeat: true
        interval: 50
        onTriggered: {
            if (step === 0) {
                const failure = root.checkPlacement();
                if (failure) return Qt.exit(failure);
                if (root.face()) return Qt.exit(10);
                layouts = UiPreferences.layoutWrites;
                UiPreferences.setSidebarClockStyle("spatial");
                ++step;
                return;
            }
            const face = root.face();
            if (!face || face.formattedTime !== "23:59") return Qt.exit(11);
            let canvas;
            for (const child of face.children) {
                canvas = child.children.find(item => item.objectFocus === 1);
                if (canvas) break;
            }
            if (!canvas || !canvas.available || !canvas._scene) return;
            if (canvas.kind !== 0 || !canvas.transparent || !canvas.spin) return Qt.exit(12);
            const instant = face.currentTime.getTime();
            TimeService.now += 1000;
            if (face.currentTime.getTime() !== instant) return Qt.exit(13);
            TimeService.now += 60000;
            UiPreferences.useTwelveHourClock = true;
            if (!face.formattedTime.startsWith("12:00") || !face.dateText.startsWith("12月31日")) return Qt.exit(14);
            TimeService.now += 900000;
            Appearance.reducedMotion = true;
            if (canvas.spin !== 0) return Qt.exit(15);
            Appearance.spatialView = "flat";
            UiPreferences.setSidebarSpatialShape("blossom");
            if (canvas.perspective !== 0 || canvas.kind !== 1) return Qt.exit(16);
            UiPreferences.setSidebarSpatialMarks(false);
            UiPreferences.setSidebarSpatialShape("ribbon");
            if (canvas.kind !== 2 || UiPreferences.layoutWrites !== layouts) return Qt.exit(17);
            clock.active = false;
            if (root.face()) return Qt.exit(18);
            clock.active = true;
            if (!root.face()) return Qt.exit(19);
            UiPreferences.setSidebarClockStyle("cookie");
            if (root.face()) return Qt.exit(20);
            Qt.exit(0);
        }
    }
    Timer { running: true; interval: 5000; onTriggered: Qt.exit(99) }
}
""", encoding="utf-8")
    return imports, probe


class SpatialClock(unittest.TestCase):
    def test_old_preferences_invalid_fields_and_legal_faces(self):
        result = run_config_js(self, """
            const normalized = prefs => {
                const record = Schema.normalizeTree({preferences: prefs}, Defs.SCHEMA, {}, []).preferences;
                return [record.sidebarClockStyle, record.sidebarSpatialShape, record.sidebarSpatialMarks];
            };
            console.log(JSON.stringify([
                normalized({}), normalized({sidebarClockStyle: "cookie"}),
                normalized({sidebarClockStyle: "spatial", sidebarSpatialShape: "ribbon", sidebarSpatialMarks: false}),
                normalized({sidebarClockStyle: "spatial", sidebarSpatialShape: "invalid", sidebarSpatialMarks: "off"}),
                normalized({sidebarClockStyle: "invalid", sidebarSpatialShape: "blossom"})
            ]));
        """)
        self.assertEqual(result, [
            ["digital", "trefoil", True], ["cookie", "trefoil", True], ["spatial", "ribbon", False],
            ["spatial", "trefoil", True], ["digital", "blossom", True],
        ])

    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
    def test_live_clock_and_placement(self):
        with TempEnv() as env:
            imports, probe = make_clock_probe(env.home)
            cmd = [str(QML_RUNNER), "-I", str(imports), str(probe)]
            result = subprocess.run(
                cmd, cwd=env.home, capture_output=True, timeout=15, text=True, encoding="utf-8",
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software"},
            )
            self.assertEqual(result.args, cmd)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for warning in ("TypeError", "ReferenceError", "Binding loop", "Cannot assign"):
            self.assertNotIn(warning, output)
