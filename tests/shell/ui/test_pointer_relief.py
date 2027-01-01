"""Passive page relief must leave hit testing and focus untouched."""
import os
import shutil
import subprocess
import unittest

from tests.shell.ui.test_m3e_controls import QML_RUNNER, _build_import_tree, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv


SCENE = r"""
import QtQuick
import QtTest
import qs.commons

Window {
    id: win
    visible: true
    width: 780
    height: 500
    property int clicks: 0
    property int wheels: 0
    property int drags: 0
    property int phase: 0
    property point before
    property point trackOrigin
    property real trackWidth
    function find(item, key) {
        if (key in item) return item;
        for (const child of item.children) {
            const match = find(child, key);
            if (match) return match;
        }
        return null;
    }
    property real oldAngle
    TestEvent { id: hand }
    Item {
        id: sheet
        x: 40; y: 40; width: 700; height: 420
        MouseArea {
            id: control
            anchors.fill: parent
            hoverEnabled: true
            onClicked: ++win.clicks
            onPositionChanged: if (pressed) ++win.drags
            onWheel: ++win.wheels
        }
        TextInput {
            id: edit
            x: 180; y: 40; width: 300; height: 56
            text: "Editable"
        }
        PreferenceSlider {
            id: row
            x: 210; y: 128; width: 280
            label: "Pointer tilt"
            valueLabel: value + "%"
            from: 0; to: 150; stepSize: 1; value: 100
            modified: value !== 100
            reserveResetSpace: true
            onMoved: next => value = next
            onCommitted: next => value = next
            onResetRequested: value = 100
        }
        PointerRelief {
            id: panel
            anchors.fill: parent
        }
    }
    function move(x, y) {
        hand.mouseMove(win.contentItem, x, y, 0, Qt.NoButton, Qt.NoModifier);
    }
    function check() {
        const track = find(row, "autoUpdateValue");
        switch (phase) {
        case 0:
            Appearance.detailMotion = "expressive";
            Appearance.pointerTilt = 1.5;
            move(12, 12);
            before = edit.mapToItem(win.contentItem, 0, 0);
            move(735, 452);
            break;
        case 1:
            if (!panel.engaged || !control.containsMouse) return 1;
            if (panel.moving) return 0;
            if (!panel.materialActive || panel.tiltAngle < 0.5 || panel.tiltAngle > 2.1) return 2;
            if (edit.mapToItem(win.contentItem, 0, 0) !== before || panel._x < 0.9) return 3;
            hand.mouseClick(win.contentItem, 739, 459, Qt.LeftButton, Qt.NoModifier, 0);
            hand.mouseWheel(win.contentItem, 600, 400, Qt.NoButton, Qt.NoModifier, 0, -120, 0);
            if (clicks !== 1 || wheels !== 1) return 4;
            hand.mousePress(win.contentItem, 671, 400, Qt.LeftButton, Qt.NoModifier, 0);
            hand.mouseMove(win.contentItem, 90, 310, 0, Qt.LeftButton, Qt.NoModifier);
            break;
        case 2:
            if (!control.pressed || !drags || panel._x < 0) return 5;
            hand.mouseRelease(win.contentItem, 90, 310, Qt.LeftButton, Qt.NoModifier, 0);
            hand.mouseClick(win.contentItem, 236, 99, Qt.LeftButton, Qt.NoModifier, 0);
            move(60, 70);
            break;
        case 3:
            if (panel.moving) return 0;
            if (panel._x > -0.8 || !edit.activeFocus || edit.mapToItem(win.contentItem, 0, 0) !== before) return 6;
            oldAngle = panel.tiltAngle;
            move(710, 410);
            if (panel.tiltAngle !== oldAngle) return 7;
            move(12, 12);
            if (!panel.materialActive) return 8;
            break;
        case 4:
            if (panel.moving) return 0;
            if (panel.engaged || panel.materialActive || panel.tiltAngle) return 9;
            Appearance.pointerTilt = 0;
            move(60, 70);
            panel.originEdge = "left";
            panel.arrive();
            break;
        case 5:
            if (panel.engaged) return 10;
            if (panel.arrival <= 0) return 0;
            if (!panel.materialActive || panel._pitchX >= 0) return 11;
            oldAngle = panel.tiltAngle;
            const x = panel._pitchX, light = panel._lightY;
            panel.originEdge = "bottom";
            panel.arrive();
            if (Math.abs(panel.tiltAngle - oldAngle) > 0.001
                || Math.abs(panel._pitchX - x) > 0.001 || Math.abs(panel._lightY - light) > 0.001) return 12;
            Appearance.lowPower = true;
            if (panel.materialActive || panel.moving || panel.arrival || panel.tiltAngle) return 13;
            Appearance.lowPower = false;
            Appearance.pointerTilt = 1;
            move(680, 390);
            break;
        case 6:
            if (!panel.materialActive) return 0;
            sheet.visible = false;
            if (panel.materialActive || panel.moving || panel.tiltAngle) return 14;
            sheet.visible = true;
            Appearance.reducedMotion = true;
            panel.transition = 1;
            move(95, 90);
            if (panel.materialActive || panel.moving || !edit.focus) return 15;
            Appearance.reducedMotion = false;
            panel.transition = 0;
            trackOrigin = track.mapToItem(win.contentItem, 0, 0);
            trackWidth = track.width;
            hand.mousePress(track, track.width * 0.67, track.height / 2, Qt.LeftButton, Qt.NoModifier, 0);
            hand.mouseMove(track, 3, track.height / 2, 0, Qt.LeftButton, Qt.NoModifier);
            break;
        case 7:
            if (!row.modified || !track.pressed || track.width !== trackWidth
                || track.mapToItem(win.contentItem, 0, 0) !== trackOrigin) return 16;
            hand.mouseRelease(track, 3, track.height / 2, Qt.LeftButton, Qt.NoModifier, 0);
            const reset = find(row, "iconFill");
            if (!reset || reset.icon !== "restart_alt") return 17;
            hand.mouseClick(reset, reset.width / 2, reset.height / 2, Qt.LeftButton, Qt.NoModifier, 0);
            break;
        case 8:
            if (row.modified || track.width !== trackWidth
                || track.mapToItem(win.contentItem, 0, 0) !== trackOrigin) return 18;
            return 80;
        }
        ++phase;
        return 0;
    }
    Timer {
        interval: 30; repeat: true; running: true
        onTriggered: {
            const result = win.check();
            if (result) Qt.exit(result);
        }
    }
    Timer { interval: 6000; running: true; onTriggered: Qt.exit(90 + win.phase) }
}
"""


@unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
class PointerRelief(unittest.TestCase):
    def test_input_reversal_and_retirement(self):
        with TempEnv() as env:
            _build_import_tree(env.home)
            shutil.copyfile(SHELL_DIR / "ui/PointerRelief.qml", env.home / "PointerRelief.qml")
            for name in ("PreferenceSlider.qml", "ConnectedRect.qml"):
                shutil.copyfile(SHELL_DIR / "ui/preferences" / name, env.home / name)
            ui = env.home / "qs/ui"
            (ui / "StyledText.qml").write_text("import QtQuick\nText {}", encoding="utf-8")
            (ui / "PopupToolTip.qml").write_text(
                "import QtQuick\nItem { property string text; property bool extraVisibleCondition }", encoding="utf-8",
            )
            _write_qmldir(ui, "qs.ui", list(ui.glob("*.qml")))
            i18n = env.home / "qs/commons/i18n"
            i18n.mkdir()
            (i18n / "I18n.qml").write_text(
                "pragma Singleton\nimport QtQuick\nQtObject { function tr(s) { return s; } }", encoding="utf-8",
            )
            _write_qmldir(i18n, "qs.commons.i18n", [i18n / "I18n.qml"])
            probe = env.home / "Probe.qml"
            probe.write_text(SCENE, encoding="utf-8")
            cmd = [str(QML_RUNNER), "-I", str(env.home), str(probe)]
            result = subprocess.run(
                cmd, cwd=env.home, capture_output=True, text=True, timeout=15,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                     "QT_ASSUME_STDERR_HAS_CONSOLE": "1", "QSG_RENDER_LOOP": "basic"},
            )
            self.assertEqual(result.args, cmd)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 80, output)
        for error in ("TypeError", "ReferenceError", "Binding loop", "Cannot assign", "Unable to assign"):
            self.assertNotIn(error, output)
