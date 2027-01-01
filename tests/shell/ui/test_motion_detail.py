"""Exercise interactive motion, fallback geometry and interrupted reveals on Qt."""

import os
import re
import shutil
import subprocess
import unittest

from tests.shell.ui.test_m3e_controls import QML_RUNNER, _build_import_tree
from tests.utils import SHELL_DIR, TempEnv


CONTROLS = """import QtQuick
import QtQuick.Window
import qs.commons
import qs.ui.m3 as M3

Window {
    id: win
    visible: true
    width: 640; height: 400

    M3.Button { id: button; icon: "add"; text: "Add" }
    M3.IconButton { id: icon; icon: "add" }
    M3.StateLayer { id: layer; width: 200; height: 48; hovered: true }
    M3.Switch { id: sw; autoToggle: false; property int requests: 0; onToggled: ++requests }
    M3.Slider { id: slider; from: 0; to: 10; value: 3; stepSize: 3 }
    M3.Slider {
        id: precision
        y: 160; stepSize: 0.05; showValueIndicator: false
        property int commits: 0
        property int refusals: 0
        onCommitted: ++commits
        onLockedInteraction: ++refusals
    }
    M3.LoadingIndicator { id: busy }
    M3.TextField { id: field; label: "Name"; forceFocused: true }
    Item { width: 80; height: 40; M3.FocusIndicator { id: ring; active: true } }
    M3.ButtonGroup {
        id: group
        model: [{text:"A"}, {text:"Much longer label"}, {icon:"edit"}]
    }
    M3.ButtonGroup {
        id: segments
        x: 20; y: 280
        variant: "connected"
        selectedIndex: 0
        property bool mirrored: false
        LayoutMirroring.enabled: segments.mirrored
        LayoutMirroring.childrenInherit: true
        model: [{text:"A"}, {text:"B", enabled:false}, {icon:"edit"}, {text:"D"}]
    }

    function segmentKey(key, mods = Qt.NoModifier) {
        const event = { key: key, modifiers: mods, accepted: false };
        segments._handleSegmentKey(event);
        return event.accepted;
    }

    function wheel(angle, pixels = 0, mods = Qt.NoModifier) {
        const event = { angleDelta: Qt.point(0, angle), pixelDelta: Qt.point(0, pixels), modifiers: mods, accepted: true };
        precision._handleWheel(event);
        return event.accepted;
    }

    function check(value, message) {
        if (!value)
            throw new Error(message);
    }

    function run() {
        check(M3Motion.detailMotion === "subtle" && M3Motion.travelScale === 0.6, "default travel");
        check(M3Tokens.focusWidth === 2 && ring._outer === 3 && field.strokeWidth === 2, "default strokes");
        check(M3Motion.staggerDelay(0) === 0 && M3Motion.staggerDelay(-1) === 0, "first item waits");
        Appearance.detailMotion = "expressive";
        Appearance.motionSpeedScale = 2;
        Appearance.staggerScale = 0.5;
        Appearance.pressScale = 30;
        Appearance.travelScale = 0.25;
        Appearance.shakeScale = 0.75;
        Appearance.defocusScale = -1;
        check(M3Motion.staggerDelay(2) === 12 && M3Motion.staggerDelay(2000) === 120, "bounded stagger");
        check(M3Motion.travelScale === 0.25 && M3Motion.pressScale === 1.5, "separate axes");
        check(M3Motion.shakeScale === 0.75 && M3Motion.defocusScale === 0, "feedback axes");
        Appearance.focusWidth = 10;
        Appearance.stateLayerScale = 4;
        check(ring._outer === 5 && field.strokeWidth === 4 && M3Tokens.stateLayerScale === 1.5, "visual caps");
        check(M3Tokens.stateOpacity.disabledContent === 0.38, "disabled opacity changed");

        button.forcePressed = icon.forcePressed = true;
        check(button.children[0].symbolScale < 1 && icon.children[0].symbolScale < 1, "press feedback");
        check(button.scale === 1 && icon.scale === 1, "scaled the click target");
        const buttons = [0, 1, 2].map(i => group.segmentItemAt(i).item);
        for (const b of buttons)
            b._ready = false;
        group.pressedIndex = 1;
        const widths = buttons.map(b => b.extraWidthDelta);
        check(widths[1] > 0 && widths[0] + widths[1] + widths[2] === 0, "mixed buttons shift the row");
        check(buttons.every(b => b.implicitWidth >= b.minimumContentWidth), "compressed below content");

        segments._buttonAt(0).forceActiveFocus(Qt.TabFocusReason);
        check(segmentKey(Qt.Key_Right) && segments._focusIndex === 2, "disabled segment did not skip");
        check(segments.selectedIndex === 0 && segments.segmentItemAt(2).z > segments.segmentItemAt(3).z, "selection or ring changed");
        check(!segmentKey(Qt.Key_Down) && !segmentKey(Qt.Key_Left, Qt.ControlModifier), "stole a host shortcut");
        check(segmentKey(Qt.Key_End) && segments._focusIndex === 3, "logical end");
        segments.mirrored = true;
        check(segmentKey(Qt.Key_Right) && segments._focusIndex === 2, "mirrored arrows");
        check(segments._buttonAt(3).overrideTopLeftRadius === M3Tokens.shape.full, "mirrored corners");
        button.forceActiveFocus(Qt.TabFocusReason);
        check(!segmentKey(Qt.Key_Home) && segments.segmentItemAt(2).z === 0, "group retained focus");

        const tint = layer.children.find(c => c.strength !== undefined);
        check(tint && Math.abs(tint.opacity - 0.12) < 0.0001, "scaled hover");
        layer.pressed = true;
        layer.startRipple(23, 19);
        check(layer._rippleActive && layer.pressX === 23 && tint.opacity === 0, "stacking ripple and hover");
        layer.pressed = false;
        layer.startRipple(50, 8);
        check(layer.pressX === 50 && layer._rippleHeld, "rapid re-press");
        layer.visible = false;
        check(!layer._rippleActive && !layer._rippleHeld && layer.rippleProgress === 0, "hidden ripple");
        layer.visible = true;
        layer.pressed = true;
        Appearance.reducedMotion = true;
        check(!M3Motion.detailEnabled && !M3Motion.travelEnabled && !busy.activeMotion, "reduced motion");
        check(!layer._rippleActive && layer._tintPressed && layer.active, "lost static pressed feedback");
        check(M3Motion.staggerDelay(8) === 0 && !buttons.some(b => b.extraWidthDelta), "reduced spacing");
        check(button.children[0].symbolScale === 1 && icon.children[0].symbolScale === 1, "reduced press");
        slider.Accessible.increaseAction();
        check(slider.value === 6 && slider.displayNormalized === 0.6, "accessible step");
        slider.locked = true;
        slider.Accessible.decreaseAction();
        check(slider.value === 6 && slider._snapValue(10) === 10, "lock or end point");
        slider.locked = false;
        slider.value = 10;
        slider.Accessible.decreaseAction();
        check(slider.discreteStopCount === 5 && slider.value === 9 && slider._snapValue(9.6) === 10, "partial final step");
        slider.Accessible.increaseAction();
        check(slider.value === 10, "last step unreachable");
        check(!wheel(120), "disabled wheel consumed parent scroll");
        precision.wheelEnabled = true;
        for (let i = 0; i < 8; ++i)
            check(wheel(15), "lost fractional detent");
        check(precision.commits === 1 && precision.value === 0.55, "precision wheel multiplied one detent");
        check(wheel(-240) && precision.value === 0.45, "lost second detent");
        check(wheel(80) && wheel(-80) && wheel(-40) && precision.value === 0.4, "wheel reversal");
        check(!wheel(0, 10) && !wheel(120, 0, Qt.ControlModifier), "stole a gesture");
        precision.forceActiveFocus(Qt.TabFocusReason);
        check(wheel(0, 20) && wheel(0, 20) && precision.value === 0.45, "focused trackpad");
        precision.value = 1;
        check(!wheel(120), "nested scroll trapped at maximum");
        precision.locked = true;
        for (let i = 0; i < 8; ++i)
            wheel(15);
        check(precision.refusals === 1 && precision.value === 1, "lock feedback per wheel event");
        sw.Accessible.pressAction();
        check(sw.requests === 1 && !sw.checked, "controlled switch lost its binding");
        Appearance.reducedMotion = false;
        Appearance.detailMotion = "off";
        check(M3Motion.pressScale === 0 && M3Motion.travelScale === 0 && M3Motion.staggerScale === 0, "off");
        check(M3Motion.shakeScale === 0 && M3Motion.defocusScale === 0, "feedback still enabled");
        Appearance.detailMotion = "expressive";
        check(M3Motion.travelScale === 0.25 && M3Motion.staggerScale === 0.5, "preferences lost");
        check(layer._tintPressed && !layer._rippleActive, "press lost after restoring motion");
        layer.pressed = false;
        layer.startRipple(19, 12);
        layer.finishRipple();
        slider.forcePressed = true;
        check(slider.children.some(c => c.wanted && c.item), "missing value pill");
        dismissPill.start();
        settle.start();
    }

    Timer { running: true; interval: 40; onTriggered: win.run() }
    Timer { id: dismissPill; interval: 110; onTriggered: slider.forcePressed = false }
    Timer {
        id: settle
        interval: 450
        onTriggered: {
            win.check(!layer._rippleActive && !layer._rippleHeld && layer.rippleProgress === 0, "release not cleared");
            win.check(!layer.children.some(c => c.item), "idle layer retained its ripple");
            win.check(!slider.children.some(c => c.wanted !== undefined && c.item), "idle slider retained its value pill");
            Qt.exit(0);
        }
    }
    Timer { running: true; interval: 5000; onTriggered: Qt.exit(99) }
}
"""

REVEALS = """import QtQuick
import QtQuick.Window
import qs.commons
import qs.ui.m3 as M3

Window {
    id: win
    width: 400; height: 240
    visible: true
    property int stage: 0
    property int opens: 0
    property int closes: 0
    property int discardedOpens: 0

    // Mirrors a settings preview switching away from a loaded page in the
    // same event turn in which its nested panel first appeared.
    Loader {
        id: transientPage
        active: false
        sourceComponent: Item {
            M3.RevealContainer {
                width: 250; height: 160
                open: true
                onOpened: ++win.discardedOpens
                M3.Button { text: "Action" }
                M3.IconButton { icon: "close" }
                M3.Switch {}
                M3.Slider {}
                M3.TextField { label: "Label" }
                M3.LoadingIndicator {}
            }
        }
    }

    M3.RevealContainer {
        id: dock
        open: true; animateOnMount: false; controllerOnly: true
        revealMode: "slide"; originEdge: "bottom"
        onOpened: ++win.opens
        onClosed: ++win.closes
    }
    M3.RevealContainer {
        id: panel
        width: 300; height: 120
        revealMode: "grow"; originEdge: "top"; fadeEnabled: false
    }

    function check(ok, message) {
        if (!ok)
            throw new Error(message);
    }

    Timer {
        interval: 16
        repeat: true
        running: true
        onTriggered: {
            const host = panel.children[0];
            win.check(dock.visualOpacity >= 0 && dock.visualOpacity <= 1, "opacity overshoot");
            switch (win.stage) {
            case 0:
                win.check(dock.settled && win.opens === 1 && dock.visualOpacity === 1, "resident mount");
                for (let i = 0; i < 3; ++i) {
                    transientPage.active = true;
                    win.check(transientPage.item, "preview mount");
                    transientPage.active = false;
                }
                Appearance.motionSpeedScale = 0.5;
                dock.open = false;
                ++win.stage;
                break;
            case 1:
                if (dock.spatialProgress >= 0.98) return;
                const at = dock.visualProgress;
                win.check(at > 0 && dock.visualOpacity === 1, "slide ended prematurely");
                for (let i = 0; i < 7; ++i)
                    dock.open = !dock.open;
                win.check(dock.open && Math.abs(dock.visualProgress - at) < 0.0001, "reversal snapped");
                ++win.stage;
                break;
            case 2:
                if (!dock.settled) return;
                win.check(win.opens === 2 && !win.closes, "stale signals after reversal");
                dock.open = false;
                ++win.stage;
                break;
            case 3:
                if (dock.spatialProgress >= 0.98) return;
                Appearance.travelScale = 0;
                win.check(dock.fadeOnly && dock.visualProgress === 1 && dock.visualOpacity > 0, "switch to fade");
                Appearance.travelScale = 1;
                win.check(dock.fadeOnly, "restarted a cancelled slide");
                ++win.stage;
                break;
            case 4:
                if (dock.presented) return;
                win.check(win.closes === 1 && !dock.visualOpacity, "close did not finish");
                Appearance.motionSpeedScale = 2;
                Appearance.detailMotion = "off";
                panel.open = true;
                win.check(panel.fadeOnly && panel.visualProgress === 1 && host.scale === 1, "grow fallback");
                win.check(host.transform[1].y === 0 && host.opacity < 1, "visible before fade in");
                ++win.stage;
                break;
            case 5:
                if (!panel.settled) return;
                win.check(host.opacity === 1, "not visible");
                panel.open = false;
                win.check(panel.presented && host.opacity === 1, "hidden before fade out");
                ++win.stage;
                break;
            case 6:
                if (panel.presented) return;
                win.check(!host.visible && !host.opacity, "residual panel");
                Appearance.detailMotion = "expressive";
                Appearance.reducedMotion = true;
                dock.open = true;
                win.check(dock.fadeOnly && dock.visualProgress === 1 && dock.visualOpacity < 1, "drawer fallback");
                ++win.stage;
                break;
            case 7:
                if (!dock.settled) return;
                win.check(win.opens === 3 && dock.visualOpacity === 1, "reopening lost");
                dock.open = false;
                ++win.stage;
                break;
            case 8:
                if (dock.presented) return;
                win.check(!dock.visualOpacity && win.closes === 2, "closed signal count");
                win.check(!transientPage.item && win.discardedOpens === 0, "disposed preview fired");
                Qt.exit(0);
            }
        }
    }
    Timer { interval: 7000; running: true; onTriggered: { console.error("timeout", win.stage); Qt.exit(99); } }
}
"""


SHAPES = """import QtQuick
import QtQuick.Window
import qs.commons
import qs.ui.m3 as M3

Window {
    id: win
    visible: true; width: 280; height: 180
    property int stage: 0
    property real angle: 0
    M3.LoadingIndicator { id: busy }

    function check(ok, message) {
        if (!ok)
            throw new Error(message);
    }

    Timer {
        interval: 45; running: true; repeat: true
        onTriggered: {
            const host = busy.children.find(c => c.children.length && c.children[0].animateMorph !== undefined);
            const canvas = host.children[0];
            if (win.stage === 0) {
                if (!busy.shapeIndex || !busy._stepRotation) return;
                busy.shapeIndex = (busy.shapeIndex + 1) % busy.shapes.length;
                win.check(canvas.animation.running && canvas.morph, "morph did not start");
                Appearance.reducedMotion = true;
                win.angle = host.rotation;
                win.check(!canvas.animation.running && !canvas.morph && canvas.progress === 1, "morph still active");
            } else if (win.stage === 1) {
                win.check(win.angle === host.rotation, "residual rotation");
                busy.shapeIndex = (busy.shapeIndex + 1) % busy.shapes.length;
                win.check(!canvas.morph && !canvas.animation.running, "static shape built a morph");
                Appearance.reducedMotion = false;
                busy.shapeIndex = (busy.shapeIndex + 1) % busy.shapes.length;
                win.check(canvas.animation.running && canvas.morph, "morph did not restart");
                busy.visible = false;
                win.angle = host.rotation;
            } else {
                win.check(!canvas.animation.running && !canvas.morph && win.angle === host.rotation, "hidden animation");
                Qt.exit(0);
            }
            ++win.stage;
        }
    }
    Timer { running: true; interval: 5000; onTriggered: Qt.exit(99) }
}
"""

LEGACY = """import QtQuick
import QtQuick.Window
import qs.commons
import qs.ui.m3 as M3

Window {
    visible: true; width: 360; height: 240
    M3.RevealContainer {
        id: drawer
        property int starts: 0
        property int stops: 0
        revealMode: "slide"
        onOpened: ++starts
        onClosed: ++stops
    }
    Timer {
        running: true; interval: 40
        onTriggered: {
            if (M3Motion.detailMotion !== "subtle" || M3Motion.travelScale !== 0.6
                    || M3Motion.shakeScale !== 0.6 || M3Motion.defocusScale !== 0.6
                    || M3Tokens.stateLayerScale !== 1 || M3Tokens.focusWidth !== 2)
                throw new Error("legacy defaults");
            drawer.open = true;
            Appearance.animationsEnabled = false;
            if (!drawer.settled || drawer.starts !== 1 || M3Motion.detailEnabled)
                throw new Error("disabled while opening");
            Appearance.animationsEnabled = true;
            drawer.open = false;
            Appearance.animationsEnabled = false;
            if (drawer.presented || drawer.stops !== 1 || drawer.visualOpacity)
                throw new Error("disabled while closing");
            Qt.exit(0);
        }
    }
    Timer { running: true; interval: 4000; onTriggered: Qt.exit(99) }
}
"""


def _install_legacy_appearance(imports):
    # _build_import_tree links to the repository. Switch only the temporary
    # module catalog to a copied, older Appearance contract.
    commons = imports / "qs/commons"
    body = (commons / "Appearance.qml").read_text(encoding="utf-8")
    body = re.sub(
        r"^    property \w+ (?:detailMotion|travelScale|pressScale|staggerScale|shakeScale|defocusScale|focusWidth|stateLayerScale):.*$",
        "", body, flags=re.MULTILINE,
    )
    body = body.replace("readonly property bool animationsEnabled:", "property bool animationsEnabled:")
    (commons / "LegacyAppearance.qml").write_text(body, encoding="utf-8")
    index = commons / "qmldir"
    index.write_text(index.read_text(encoding="utf-8").replace(" Appearance.qml", " LegacyAppearance.qml"), encoding="utf-8")


class MotionDetailTest(unittest.TestCase):
    def test_clipboard_uses_effective_progress_for_the_panel_and_scrim(self):
        with TempEnv():
            body = (SHELL_DIR / "plugins/clipboard/ClipboardWindow.qml").read_text(encoding="utf-8")
            panel = body.split("id: panelContainer", 1)[1].split("Keys.priority", 1)[0]
            self.assertIn("opacity: panelReveal.visualOpacity", panel)
            self.assertRegex(panel, r"scale:[^\n]*panelReveal\.visualProgress")
            self.assertRegex(panel, r"y:[^\n]*panelReveal\.visualProgress")
            self.assertIn("M3Tokens.color.m3scrim, panelReveal.visualOpacity", body)
            self.assertIn("root.visible && panelReveal.settled", body)

    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
    def test_control_feedback_and_reveal_lifecycle(self):
        with TempEnv() as env:
            imports = env.home / "imports"
            _build_import_tree(imports)
            m3 = imports / "qs/ui/m3"
            shutil.copyfile(SHELL_DIR / "ui/m3/RevealContainer.qml", m3 / "RevealContainer.qml")
            with (m3 / "qmldir").open("a", encoding="utf-8") as module:
                module.write("RevealContainer 1.0 RevealContainer.qml\n")
            for name, source in (("controls", CONTROLS), ("reveals", REVEALS), ("shapes", SHAPES), ("legacy", LEGACY)):
                with self.subTest(name=name):
                    if name == "legacy":
                        _install_legacy_appearance(imports)
                    probe = env.home / f"{name}.qml"
                    probe.write_text(source, encoding="utf-8")
                    result = subprocess.run(
                        [str(QML_RUNNER), "-I", str(imports), str(probe)],
                        cwd=env.home, capture_output=True, text=True, timeout=16,
                        env={**os.environ, "QT_QPA_PLATFORM": "offscreen",
                             "QT_QUICK_BACKEND": "software", "QML_IMPORT_PATH": str(imports),
                             "QT_ASSUME_STDERR_HAS_CONSOLE": "1"},
                    )
                    self.assertEqual(result.args, [str(QML_RUNNER), "-I", str(imports), str(probe)])
                    output = result.stdout + result.stderr
                    self.assertEqual(result.returncode, 0, output)
                    for warning in ("Binding loop", "Cannot assign", "Unable to assign", "TypeError", "ReferenceError",
                                    "Error:", "invalid context", "delayed function evaluation"):
                        self.assertNotIn(warning, output)
