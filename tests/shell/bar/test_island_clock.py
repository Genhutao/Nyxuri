"""Run the actual island clock with a controllable minute source and font."""
from __future__ import annotations

import os
import re
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.shell.sidebars.test_sidebars_m3 import QML_RUNNER, _setup_mock_qs_tree
from tests.utils import SHELL_DIR, TempEnv

CLOCK = SHELL_DIR / "plugins/bar/island/clock/ClockContent.qml"


def clock_tree(home: Path):
    imports = _setup_mock_qs_tree(home)
    commons = imports / "qs/commons"
    services = imports / "qs/services"
    target = imports / "qs/plugins/bar/island/clock"
    target.mkdir(parents=True)
    shutil.copyfile(CLOCK, target / CLOCK.name)
    shutil.copyfile(SHELL_DIR / "commons/DateFormat.js", commons / "DateFormat.js")

    # Retain the production color computations. Only the Quickshell singleton
    # wrapper is unavailable in plain Qt's offscreen runner.
    colors = (SHELL_DIR / "commons/ColorUtils.qml").read_text(encoding="utf-8")
    colors = colors.replace("import Quickshell\n", "").replace("Singleton {", "QtObject {")
    (commons / "ColorUtils.qml").write_text(colors, encoding="utf-8")
    with (commons / "qmldir").open("a", encoding="utf-8") as f:
        f.write("singleton ColorUtils 1.0 ColorUtils.qml\n")
    fonts = commons / "Fonts.qml"
    fonts.write_text(fonts.read_text(encoding="utf-8").replace("QtObject {", """QtObject {
    property string systemClock: "sans-serif"
    property string bundledFamilyName: "Google Sans Flex"
    property bool bundledFamilyAvailable: false
"""), encoding="utf-8")
    appearance = commons / "Appearance.qml"
    appearance.write_text(appearance.read_text(encoding="utf-8").replace("QtObject {", """QtObject {
    property QtObject colors: QtObject { property color colLayer0: "#111417" }
""", 1), encoding="utf-8")

    def singleton(name, body):
        path = services / f"{name}.qml"
        if not path.exists():
            with (services / "qmldir").open("a", encoding="utf-8") as f:
                f.write(f"singleton {name} 1.0 {name}.qml\n")
        path.write_text("pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}\n", encoding="utf-8")

    singleton("DateTime", "property date currentDate: new Date(2026, 11, 31, 23, 59)")
    singleton("I18nService", 'property string language: "en_US"')
    singleton("UiPreferences", "property bool useTwelveHourClock: true")
    options = (SHELL_DIR / "services/personalization/PersonalizationOptions.js").read_text(encoding="utf-8")
    props = [
        "property bool islandHideDate: false",
        "property int horizontalClockFontSize: 22",
        "property var horizontalClockAxes: ({})",
        "property var horizontalClockDigits: ({})",
    ]
    for suffix in ("AxisDefaults", "AxisMinimums", "AxisMaximums", "DigitDefaults"):
        key = "horizontalClock" + suffix
        match = re.search(rf"var {key} = (\{{.*?\n\}});", options, re.DOTALL)
        props.append(f"property var {key}: ({match[1]})")
    singleton("PersonalizationConfig", "\n".join(props))
    return imports, target


PROBE = """import QtQuick
import qs.commons
import qs.services

Item {
    width: 440
    height: 340
    ClockContent { id: clock; crossSize: 24 }
    function digits() {
        return [clock.h0,clock.h1,clock.m0,clock.m1].join("") + clock.periodLead;
    }
    function checkRow() {
        if (clock.implicitWidth <= 0 || clock.implicitHeight <= 0 || clock.implicitHeight > clock.crossSize)
            return false;
        return ColorUtils.contrastRatio(clock.secondaryInk,clock.surfaceColor) >= 4.5
            && ColorUtils.contrastRatio(clock.primaryInk,clock.surfaceColor) >= 4.5;
    }
    Timer {
        interval: 60
        running: true
        repeat: true
        property int step: 0
        onTriggered: {
            ++step;
            if (step === 1) {
                if (!checkRow() || digits() !== "1159P") { Qt.exit(10); return; }
                DateTime.currentDate = new Date(2027,0,1,0,0);
                I18nService.language = "zh_CN";
            } else if (step === 2) {
                if (digits() !== "1200A" || clock.dateStr.indexOf("01月01日") !== 0) { Qt.exit(11); return; }
                UiPreferences.useTwelveHourClock = false;
                Fonts.systemClock = "no-such-test-font";
                PersonalizationConfig.horizontalClockFontSize = 28;
                PersonalizationConfig.horizontalClockDigits = ({h0:{y:-6,rotation:12},h1:{y:6,rotation:-12}});
                clock.surfaceColor = "#f7f7f7";
            } else if (step === 3) {
                if (!checkRow() || digits() !== "0000A") { Qt.exit(12); return; }
                clock.edge = "left";
                clock.crossSize = 28;
                DateTime.currentDate = new Date(2027,0,1,12,7);
                UiPreferences.useTwelveHourClock = true;
            } else if (step === 4) {
                if (digits() !== "1207P" || clock.implicitWidth <= 0 || clock.implicitWidth > 28
                    || clock.implicitHeight <= 28) { Qt.exit(13); return; }
                clock.edge = "bottom";
                clock.widthLimit = 156;
            } else if (step === 5) {
                if (!checkRow() || clock.implicitWidth > 156) { Qt.exit(14); return; }
                Qt.exit(0);
            }
        }
    }
}
"""


class IslandClockTest(unittest.TestCase):
    def setUp(self):
        self.temp = self.enterContext(TempEnv())

    def test_no_redundant_second_ticker_or_multiline_digit_strip(self):
        text = CLOCK.read_text(encoding="utf-8")
        self.assertIn("DateTime.currentDate", text)
        self.assertNotIn("Timer {", text)
        self.assertNotIn("Text.FixedHeight", text)
        self.assertIn("clip: slide.running", text)
        self.assertIn("M3Motion.activeFor(glyph)", text)

    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 qml runner not available")
    def test_offscreen_clock_rollover_rail_and_fallback_fonts(self):
        imports, folder = clock_tree(self.temp.home)
        probe = folder / "probe.qml"
        probe.write_text(PROBE, encoding="utf-8")
        result = subprocess.run(
            [str(QML_RUNNER), str(probe)],
            cwd=self.temp.home,
            timeout=30,
            capture_output=True,
            text=True,
            env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QML_IMPORT_PATH": str(imports),
                 "QML2_IMPORT_PATH": str(imports), "LC_ALL": "C.UTF-8"},
        )
        self.assertEqual(result.args, [str(QML_RUNNER), str(probe)])
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("Binding loop", result.stderr)
        self.assertNotIn("TypeError", result.stderr)
