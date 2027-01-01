"""Real Qt projection, hit testing and retirement of the transient depth plate."""
import os
import shutil
import subprocess
import unittest

from tests.shell.ui.test_m3e_controls import QML_RUNNER, _build_import_tree
from tests.utils import SHELL_DIR, TempEnv


SCENE = r"""
import QtQuick
import QtTest
import qs.commons

Window {
    id: win
    width: 740
    height: 526
    visible: true
    property int hits: 0
    property int misses: 0
    property int frames: 0
    property point lastHit
    property Item parentAtMount
    property bool failed: false
    readonly property Item loader: panel.children.find(item => "sourceComponent" in item)
    onFrameSwapped: ++frames

    TestEvent { id: hand }
    MouseArea { anchors.fill: parent; onClicked: ++win.misses }
    DepthTransition {
        id: panel
        x: 113
        y: 148
        width: 410
        height: 96
        radius: 24
        open: false
        animateOnMount: false
        Rectangle {
            id: face
            anchors.fill: parent
            color: Qt.alpha(M3Tokens.color.m3surface, 0.82)
            radius: panel.radius
            activeFocusOnTab: true
            MouseArea {
                anchors.fill: parent
                onClicked: event => {
                    ++win.hits;
                    win.lastHit = Qt.point(event.x, event.y);
                }
            }
        }
    }
    function check(ok, detail) {
        if (!ok && !win.failed) {
            win.failed = true;
            console.warn("DEPTH_FAILURE", detail, panel.edge, panel.width, panel.height, panel.progress);
            Qt.exit(16);
        }
    }
    function closeTo(a, b, allowed = 0.002) {
        return Number.isFinite(a) && Math.abs(a - b) <= allowed;
    }
    function idle(reason) {
        win.check(!panel.lifted && !win.loader.active && !win.loader.item && panel.progress === 0
            && panel.angle === 0 && panel.thickness === 0 && face.parent === win.parentAtMount
            && face.parent.transform.length === 0 && !face.layer.enabled && !panel.layer.enabled
            && face.mapToItem(panel, 0, 0) === Qt.point(0, 0), reason);
    }
    function done() {
        if (!win.failed)
            Qt.exit(panel.GraphicsInfo.api === GraphicsInfo.Software ? 80 : 81);
    }
    Component.onCompleted: {
        Appearance.detailMotion = "expressive";
        Appearance.spatialDepth = 1;
        win.parentAtMount = face.parent;
        win.requestActivate();
    }
    Timer { running: true; interval: 12000; onTriggered: Qt.exit(99) }
    // TEST BODY
}
"""


GEOMETRY = SCENE.replace("// TEST BODY", r"""
    function verifyGeometry(amount) {
        const w = panel.width, h = panel.height;
        const side = panel.edge === "left" || panel.edge === "right";
        const slices = win.loader.item.children.filter(item => "border" in item);
        win.check(face.width === w && face.height === h && face.parent === win.parentAtMount
            && face.parent.transform.length === 1 && !face.parent.layer.enabled && !win.loader.enabled, "live face");
        win.check(panel.lifted && win.closeTo(panel.progress, amount)
            && win.closeTo(panel.angle, amount * (side ? 24 : 38))
            && win.closeTo(panel.thickness, Math.min(M3Tokens.dp(19), Math.min(w, h) * 0.19) * amount), "amplitude");
        win.check(slices.length === 6 && slices[0].border.color !== slices[5].border.color, "lit rim");
        for (const item of [face, ...slices]) {
            for (const x of [0, w]) for (const y of [0, h]) {
                const p = item.mapToItem(panel, x, y);
                win.check(p.x >= -0.01 && p.x <= w + 0.01 && p.y >= -0.01 && p.y <= h + 0.01, "outside");
                const q = item.mapFromItem(panel, p.x, p.y);
                win.check(win.closeTo(q.x, x) && win.closeTo(q.y, y), "inverse");
            }
        }
    }
    function click(x, y) {
        const p = face.mapToItem(win.contentItem, x, y);
        const before = win.hits;
        hand.mouseClick(win.contentItem, Math.round(p.x), Math.round(p.y), Qt.LeftButton, Qt.NoModifier, 0);
        win.check(win.hits === before + 1 && win.closeTo(win.lastHit.x, x, 1.3)
            && win.closeTo(win.lastHit.y, y, 1.3), "hit transformed control");
    }
    Timer {
        running: true
        interval: 70
        onTriggered: {
            win.idle("initial");
            face.forceActiveFocus(Qt.TabFocusReason);
            for (const size of [[410, 96], [460, 86], [420, 420], [360, 820], [1920, 1080],
                                [4096, 90], [42, 4096], [1, 1], [0.25, 2]]) {
                panel.width = size[0];
                panel.height = size[1];
                for (const edge of ["top", "bottom", "left", "right"]) {
                    panel.edge = edge;
                    for (const amount of [0.2, 0.6, 1]) {
                        panel.pull = amount;
                        win.verifyGeometry(amount);
                        if (win.failed) return;
                    }
                }
            }
            panel.width = 410;
            panel.height = 96;
            panel.edge = "top";
            panel.scale = 0.92;
            const a = face.mapToItem(panel, 0, 0), b = face.mapToItem(panel, 410, 0);
            const c = face.mapToItem(panel, 0, 96), d = face.mapToItem(panel, 410, 96);
            win.check((d.x - c.x) - (b.x - a.x) > 8 && c.y - a.y > 60, "perspective and legibility");
            const rim = win.loader.item.children.find(item => "border" in item);
            const top = face.mapToItem(panel, 205, 48);
            const back = rim.mapToItem(panel, 205, 48);
            win.check(back.y - top.y > 8, "thickness projects downward");
            win.click(18, 23);
            win.click(388, 72);
            const outside = panel.mapToItem(win.contentItem, 2, 2);
            hand.mouseClick(win.contentItem, outside.x, outside.y, Qt.LeftButton, Qt.NoModifier, 0);
            win.check(win.misses === 1 && win.hits === 2 && face.activeFocus, "rim cannot steal input");
            panel.scale = 1;
            Appearance.detailMotion = "subtle";
            win.verifyGeometry(0.6);
            panel.intensity = 0.5;
            win.verifyGeometry(0.3);
            panel.intensity = 0;
            win.idle("zero intensity");
            win.click(397, 70);
            win.done();
        }
    }
""")


LIFETIME = SCENE.replace("// TEST BODY", r"""
    Loader {
        id: mounted
        width: 200
        height: 130
        active: false
        property bool autoStart: true
        sourceComponent: DepthTransition {
            open: true
            animateOnMount: mounted.autoStart
        }
    }
    Timer {
        interval: 32
        repeat: true
        running: true
        property int step: 0
        property int stillFrames: 0
        property real previous: 0
        property var plate
        onTriggered: {
            switch (step) {
            case 0:
                win.idle("closed on mount");
                face.forceActiveFocus(Qt.TabFocusReason);
                panel.play();
                panel.open = true;
                panel.open = false;
                mounted.active = true;
                // The settings stage changes effective visibility while
                // its Loader attaches the freshly completed sample.
                mounted.visible = false;
                mounted.visible = true;
                break;
            case 1:
                win.idle("canceled queued start");
                if (!mounted.item.lifted || mounted.item.progress < 0.1) return;
                mounted.active = false;
                mounted.autoStart = false;
                mounted.active = true;
                panel.width = 0;
                panel.open = true;
                break;
            case 2:
                win.check(!mounted.item.lifted, "animateOnMount opt out");
                win.idle("zero width");
                panel.width = 410;
                break;
            case 3:
                if (panel.progress < 0.4) return;
                plate = win.loader.item;
                previous = panel.progress;
                panel.open = false;
                win.check(panel.progress === previous, "continuous close");
                break;
            case 4:
                if (panel.progress === previous) return;
                win.check(panel.progress > 0 && panel.progress < previous, "close reverses rise");
                previous = panel.progress;
                panel.open = true;
                panel.play();
                panel.play();
                win.check(panel.progress === previous && win.loader.item === plate, "same face on replay");
                break;
            case 5:
                if (panel.progress < 0.9) return;
                win.check(win.loader.item === plate && face.activeFocus, "kept keyboard focus");
                break;
            case 6:
                if (panel.lifted) return;
                win.idle("automatic landing");
                panel.play();
                break;
            case 7:
                if (panel.progress < 0.2) return;
                panel.visible = false;
                win.idle("hidden during rise");
                panel.visible = true;
                panel.play();
                panel.visible = false;
                break;
            case 8:
                panel.visible = true;
                win.idle("hide canceled queued replay");
                panel.play();
                break;
            case 9:
                if (panel.progress < 0.3) return;
                Appearance.lowPower = true;
                win.idle("low power during replay");
                Appearance.lowPower = false;
                break;
            case 10:
                win.idle("no replay after power recovers");
                panel.pull = 0.6;
                for (const [key, disabled, restored] of [
                    ["reducedMotion", true, false], ["detailMotion", "off", "expressive"],
                    ["spatialDepth", 0, 1], ["travelScale", 0, 1]
                ]) {
                    Appearance[key] = disabled;
                    win.idle("suppressed " + key);
                    Appearance[key] = restored;
                    win.check(win.closeTo(panel.progress, 0.6), "direct contact resumed " + key);
                }
                panel.height = 0;
                win.idle("zero height");
                panel.height = 96;
                panel.pull = 1;
                panel.pull = 0;
                win.check(panel.progress === 1, "no snap on finger-up");
                break;
            case 11:
                if (panel.progress === 1) return;
                win.check(panel.progress > 0 && panel.progress < 1, "smooth pull landing");
                panel.pull = 1;
                panel.pull = 0.35;
                win.check(win.closeTo(panel.progress, 0.35), "gesture retakes control");
                panel.pull = 0.0001;
                panel.pull = 0;
                break;
            case 12:
                win.idle("external pull already eased to zero");
                panel.pull = 1;
                panel.open = false;
                break;
            case 13:
                if (panel.lifted) return;
                win.idle("close cannot retain a stale pull");
                panel.pull = 0;
                panel.pull = 0.7;
                plate = win.loader.item;
                Appearance.motionSpeedScale = 0.5;
                Appearance.spatialView = "flat";
                break;
            case 14: {
                if (M3Motion.projection === 1) return;
                win.check(win.loader.item === plate && panel.progress > 0
                    && win.closeTo(panel.progress, 0.7 * M3Motion.projection), "projection tracks global view");
                const point = face.mapToItem(panel, 12, 8);
                Appearance.spatialView = "perspective";
                win.check(point === face.mapToItem(panel, 12, 8), "mid-flight reversal");
                break;
            }
            case 15:
                if (M3Motion.projecting) return;
                win.check(win.loader.item === plate && win.closeTo(panel.progress, 0.7), "restored contact");
                Appearance.spatialView = "flat";
                break;
            case 16:
                if (M3Motion.projecting) return;
                win.idle("flat");
                panel.pull = 0;
                panel.open = true;
                panel.play();
                Appearance.reducedMotion = true;
                Appearance.spatialView = "perspective";
                Appearance.reducedMotion = false;
                mounted.active = false;
                mounted.autoStart = true;
                for (let i = 0; i < 24; ++i) {
                    mounted.active = true;
                    mounted.item.play();
                    mounted.item.pull = 1;
                    mounted.item.pull = 0;
                    mounted.active = false;
                }
                break;
            case 17:
                win.idle("pending replay discarded after unload");
                // The final unload can still have an enqueued scene-graph
                // update on the basic render loop. Flush it with a visible
                // frame before counting swaps in the stationary scene.
                stillFrames = win.frames;
                win.color = "#102030";
                break;
            case 18:
                if (win.frames === stillFrames) return;
                break;
            case 20:
                stillFrames = win.frames;
                break;
            case 26:
                win.idle("quiet");
                win.check(stillFrames === win.frames, "no redraw after landing");
                win.done();
                break;
            }
            ++step;
        }
    }
""")


LATE_WINDOW = SCENE.replace("// TEST BODY", r"""
    Window {
        id: late
        width: 268
        height: 150
        visible: false
        DepthTransition {
            id: latePanel
            open: true
            anchors.fill: parent
        }
    }
    Timer {
        interval: 44
        repeat: true
        running: true
        property int step: 0
        onTriggered: {
            switch (step) {
            case 0:
                win.check(!latePanel.allowed && !latePanel.lifted, "no hidden start");
                late.visible = true;
                break;
            case 1:
                if (latePanel.progress < 0.1) return;
                late.visible = false;
                win.check(!latePanel.lifted && latePanel.angle === 0, "window hidden during rise");
                break;
            case 2:
                late.visible = true;
                break;
            case 4:
                win.check(!latePanel.lifted, "restoring a window must not replay its entrance");
                latePanel.play();
                break;
            case 5:
                if (!latePanel.lifted || latePanel.progress <= 0) return;
                latePanel.open = false;
                break;
            case 6:
                if (latePanel.lifted) return;
                late.visible = false;
                win.done();
                break;
            }
            ++step;
        }
    }
""")


PAGE = r"""
import QtQuick
import QtTest
import qs.commons

Window {
    id: win
    width: 960
    height: 640
    property string route: "first"
    property bool sawLift: false
    visible: true
    property int hits: 0
    TestEvent { id: hand }
    PageDepth {
        id: page
        anchors.fill: parent
        anchors.margins: 42
        MouseArea {
            id: control
            anchors.fill: parent
            onClicked: ++win.hits
        }
    }
    function flat() {
        return !page.raised && !page.defocused && !control.parent.layer.enabled
            && page.angle === 0 && page.progress === 0 && control.mapToItem(page, 0, 0) === Qt.point(0, 0);
    }
    function tap() {
        const point = control.mapToItem(win.contentItem, 76, 380);
        hand.mouseClick(win.contentItem, point.x, point.y, Qt.LeftButton, Qt.NoModifier, 0);
    }
    Component.onCompleted: {
        Appearance.detailMotion = "expressive";
        Appearance.spatialDepth = 1;
        win.requestActivate();
    }
    Timer { running: true; interval: 8000; onTriggered: Qt.exit(99) }
    Timer {
        running: true
        interval: 40
        repeat: true
        property int step: 0
        onTriggered: {
            switch (step) {
            case 0:
                if (!win.flat()) return Qt.exit(21);
                control.forceActiveFocus();
                page.position = -1;
                if (!page.raised || page.angle < 30 || page.defocused) return Qt.exit(22);
                win.tap();
                if (win.hits !== 1) return Qt.exit(23);
                page.position = 0;
                if (!win.flat()) return Qt.exit(24);
                page.vertical = true;
                page.depart(1);
                break;
            case 1:
                if (page.progress < 0.75) return;
                if (page.signedProgress >= 0) return Qt.exit(25);
                const outgoing = page.signedProgress;
                page.arrive(1);
                if (page.signedProgress !== outgoing) return Qt.exit(26);
                break;
            case 2:
                const pose = page.signedProgress;
                page.arrive(-1);
                if (page.signedProgress !== pose) return Qt.exit(27);
                break;
            case 3:
                if (page.busy) return;
                win.tap();
                if (!win.flat() || win.hits !== 2 || !control.activeFocus) return Qt.exit(28);
                page.arrive(-1);
                if (page.raised || !page.busy || page.angle !== 0) return Qt.exit(29);
                Appearance.reducedMotion = true;
                if (!win.flat()) return Qt.exit(30);
                page.arrive(1);
                Appearance.reducedMotion = false;
                if (!win.flat()) return Qt.exit(31);
                page.arrive(-1);
                page.visible = false;
                page.visible = true;
                if (!win.flat()) return Qt.exit(32);
                page.exchange(1, () => win.route = "obsolete");
                page.exchange(1, () => win.route = "second");
                if (!win.flat() || win.route !== "first") return Qt.exit(33);
                break;
            case 4:
                if (!page.raised) return;
                if (win.route === "first") {
                    if (page.mix !== 1 || page.progress >= 0.8) return Qt.exit(34);
                    win.sawLift = true;
                    return;
                }
                if (!win.sawLift || win.route !== "second" || !(page.mix < 1)) return Qt.exit(35);
                const handoff = page.signedProgress;
                page.exchange(1, () => win.route = "obsolete");
                page.exchange(-1, () => win.route = "third");
                if (page.signedProgress !== handoff || win.route !== "second") return Qt.exit(36);
                break;
            case 5:
                if (win.route === "obsolete") return Qt.exit(37);
                if (page.busy) return;
                if (!win.flat() || page.mix !== 1 || win.route !== "third") return Qt.exit(38);
                page.exchange(1, () => win.route = "reduced");
                Appearance.reducedMotion = true;
                if (!win.flat() || win.route !== "reduced" || page.busy) return Qt.exit(39);
                page.exchange(1, () => win.route = "instant");
                if (win.route !== "instant" || page.busy || page.mix !== 1) return Qt.exit(40);
                if (M3Motion.revealDepth(0) || M3Motion.revealDepth(1)
                    || M3Motion.revealDepth(0.5) !== 1 || M3Motion.revealDepth(0.01) > 0.003
                    || M3Motion.revealDepth(0.02, 0.6) !== 0.6) return Qt.exit(41);
                Appearance.reducedMotion = false;
                page.exchange(1, () => win.route = "cancelled");
                break;
            case 6:
                if (!page.raised) return;
                const lifted = page.signedProgress;
                page.settle();
                if (page.signedProgress !== lifted) return Qt.exit(42);
                break;
            case 7:
                if (page.busy) return;
                if (!win.flat() || win.route !== "instant") return Qt.exit(43);
                page.prepare(-1);
                if (page.raised) return Qt.exit(44);
                break;
            case 8:
                if (page.busy) return;
                const lead = page.signedProgress;
                if (!(lead < 0 && lead > -0.25) || !page.raised || page.mix !== 1) return Qt.exit(45);
                page.exchange(-1, () => win.route = "complete");
                if (page.signedProgress !== lead) return Qt.exit(46);
                break;
            case 9:
                if (page.busy) return;
                if (!win.flat() || win.route !== "complete") return Qt.exit(47);
                Qt.exit(80);
                break;
            }
            ++step;
        }
    }
}
"""


@unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
class DepthTransition(unittest.TestCase):
    def _run_probe(self, source, backend="software"):
        with TempEnv() as env:
            _build_import_tree(env.home)
            for name in ("DepthTransition.qml", "PageDepth.qml", "PageSlice.qml", "TransitionBlur.qml"):
                shutil.copyfile(SHELL_DIR / "ui" / name, env.home / name)
            probe = env.home / "Probe.qml"
            probe.write_text(source, encoding="utf-8")
            cmd = [str(QML_RUNNER), "-I", str(env.home), str(probe)]
            result = subprocess.run(
                cmd, cwd=env.home, timeout=20, capture_output=True, text=True, encoding="utf-8",
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": backend,
                     "QT_ASSUME_STDERR_HAS_CONSOLE": "1",
                     "QSG_RHI_BACKEND": "null", "QSG_RENDER_LOOP": "basic", "QSG_RHI_DISABLE_DISK_CACHE": "1"},
            )
            self.assertEqual(result.args, cmd)
        output = result.stdout + result.stderr
        # Only the final step returns the backend-specific completion code.
        self.assertEqual(result.returncode, {"software": 80, "rhi": 81}[backend], output)
        for warning in ("TypeError", "ReferenceError", "Binding loop", "Cannot assign", "Unable to assign",
                        "invalid context", "Error:", "is not a function"):
            self.assertNotIn(warning, output)

    def test_projection_and_input(self):
        self._run_probe(GEOMETRY)

    def test_slice_fallback_and_retirement(self):
        self._run_probe(r"""
import QtQuick
import qs.commons
Window {
    visible: true
    width: 501; height: 309
    PageSlice { id: first; anchors.fill: parent; fromEnd: false }
    PageSlice { id: second; anchors.fill: parent; portion: 1 - first.portion }
    Timer {
        running: true; interval: 80
        onTriggered: {
            Appearance.detailMotion = "expressive";
            for (const vertical of [false, true]) {
                first.vertical = second.vertical = vertical;
                for (const t of [0, 0.17, 0.5, 0.92, 0.27, 1]) {
                    first.portion = t;
                    if (first.revealed + second.revealed !== first.span) return Qt.exit(1);
                    if (first.lit !== first.partial || first.dissolving || second.dissolving) return Qt.exit(2);
                }
            }
            first.portion = 0.4;
            Appearance.lowPower = true;
            if (first.lit || second.lit || !first.partial) return Qt.exit(3);
            Appearance.lowPower = false;
            first.visible = false;
            if (first.lit || !second.lit) return Qt.exit(4);
            Qt.exit(80);
        }
    }
}
""")

    def test_full_page_reverse_focus_and_release(self):
        self._run_probe(PAGE)

    def test_projection_and_input_with_rhi(self):
        # A null RHI exercises the hardware scene graph without a GPU.
        # Assertions cover transforms and input, not the driver's pixels.
        self._run_probe(GEOMETRY, "rhi")

    def test_mount_interruption_pull_and_retirement(self):
        self._run_probe(LIFETIME)

    def test_window_appearing_after_mount(self):
        self._run_probe(LATE_WINDOW)
