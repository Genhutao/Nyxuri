"""Run the real notification host/content in a software Qt scene without DBus."""

import os
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.shell.ui.test_m3e_controls import QML_RUNNER, _build_import_tree
from tests.utils import SHELL_DIR, TempEnv


def make_notification_probe(home: Path) -> tuple[Path, Path]:
    imports = home / "imports"
    _build_import_tree(imports)

    def install(module, name, body, *, singleton=False):
        directory = imports / module.replace(".", "/")
        directory.mkdir(parents=True, exist_ok=True)
        index = directory / "qmldir"
        if not index.exists():
            index.write_text(f"module {module}\n", encoding="utf-8")
        with index.open("a", encoding="utf-8") as catalog:
            catalog.write(f"{'singleton ' if singleton else ''}{name} 1.0 {name}.qml\n")
        destination = directory / (name + ".qml")
        if isinstance(body, Path):
            shutil.copyfile(body, destination)
        else:
            prefix = "pragma Singleton\n" if singleton else ""
            destination.write_text(prefix + "import QtQuick\n" + body + "\n", encoding="utf-8")

    # Mock the compositor boundary; keep the actual Loader, reveal, list,
    # action buttons, focus and progress logic.
    install("Quickshell", "Scope", "QtObject { default property list<QtObject> content }")
    install("Quickshell", "Variants", "Instantiator {}")
    install("Quickshell", "Region", "QtObject { property Item item }")
    install("Quickshell", "Quickshell", """QtObject {
        property var screens: [{width: 1280, height: 720}]
        property Item surface
        property var panel
    }""", singleton=True)
    install("Quickshell", "PanelWindow", """import Quickshell
QtObject {
    id: win
    component Anchors: QtObject { property bool top; property bool bottom; property bool left; property bool right }
    component Margins: QtObject { property real top; property real bottom; property real left; property real right }
    property Anchors anchors: Anchors {}
    property Margins margins: Margins {}
    property var screen
    property color color
    property int exclusiveZone
    property bool visible
    property real implicitWidth
    property real implicitHeight
    property QtObject mask
    property Item contentItem: Item {
        id: client
        parent: Quickshell.surface
        width: win.implicitWidth
        height: win.implicitHeight
        visible: win.visible
    }
    default property alias data: client.data
    Component.onCompleted: Quickshell.panel = win
}""")
    install("qs.commons.i18n", "I18n", "QtObject { function tr(value) { return value; } }", singleton=True)
    for name in (
        "StyledScrollBar", "StyledListView", "StyledFlickable", "WheelScrollController",
        "HorizontalFadeFlickable", "StyledRectangularShadow", "TransitionBlur", "DepthTransition", "PointerRelief",
    ):
        install("qs.ui", name, SHELL_DIR / "ui" / (name + ".qml"))
    install("qs.ui.m3", "RevealContainer", SHELL_DIR / "ui/m3/RevealContainer.qml")
    install("qs.ui", "CompositorBlurRegion", """Item {
        property var targetWindow
        property Item backgroundItem
        property bool blurEnabled
        property real radius
    }""")
    install("qs.ui", "NotificationVisual", """Item {
        property string appIcon
        property string image
        property string summary
        property var urgency
        property string resolvedAppIcon
    }""")
    install("qs.services", "NotificationContent", SHELL_DIR / "services/NotificationContent.qml")
    for name, body in {
        "ScreenBarLayout": "function reservation(screen, edge) { return 0; }",
        "GlobalStates": "property bool screenLocked: false",
        "UiPreferences": "property bool dndEnabled: false",
        "IconThemeService": 'function resolveIcon(icon) { return ""; }',
        "ApplicationService": "function openUrl(link) {}",
        "PersonalizationConfig": """
            property string notificationPosition: "top-right"
            property int notificationWidth: 380
            property real notificationOpacity: -1
            property bool shellBlurEnabled: true""",
        "NotificationService": """
            property var popupList: []
            property int idOffset: 0
            property int calls: 0
            property bool fullscreen: false
            readonly property bool popupInhibited: UiPreferences.dndEnabled || fullscreen
            readonly property bool hasNotifs: popupList.length > 0
            function normalActions(row) { return row?.actions ?? []; }
            function defaultAction(row) { return row ? "default" : null; }
            function invokeAction(action) { action.invoke(); }
            function invokeDefaultAction(id) { ++calls; }
            function dismissPopup(id) {
                popupList = popupList.filter(row => row.notificationId !== id);
            }
            function post(text, actions) {
                const row = {
                    notificationId: ++idOffset, popup: true, summary: text, urgency: 1,
                    body: "Hello <img src='none'> world", popupStartedAt: Date.now(), popupExpiresAt: Date.now()+8000,
                    actions: actions ? [{text: "View", invoke: () => ++calls}] : []
                };
                popupList = [row, ...popupList].slice(0, 3);
                return row.notificationId;
            }""",
    }.items():
        install("qs.services", name, "import qs.services\nQtObject {\n" + body + "\n}", singleton=True)

    host = (SHELL_DIR / "plugins/notifications/NotificationPopupHost.qml").read_text(encoding="utf-8")
    without_wayland = "\n".join(
        line for line in host.splitlines()
        if not line.startswith("import Quickshell.Wayland") and "WlrLayershell." not in line
    )
    (home / "NotificationPopupHost.qml").write_text(without_wayland, encoding="utf-8")
    probe = home / "Probe.qml"
    probe.write_text(PROBE, encoding="utf-8")
    return imports, probe


PROBE = """import QtQuick
import QtQuick.Window
import Quickshell
import qs.commons
import qs.services

Window {
    width: 760; height: 680; visible: true
    id: win
    property var panel: Quickshell.panel
    property int stage: 0
    property int savedHeight: 0
    property var previousReveal
    NotificationPopupHost { id: host }
    Component.onCompleted: Quickshell.surface = win.contentItem

    function check(ok, message) {
        if (!ok)
            throw new Error(message);
    }
    function find(item, role) {
        if (!item) return null;
        if (role(item)) return item;
        for (const child of item.children) {
            const hit = find(child, role);
            if (hit) return hit;
        }
        return null;
    }
    function hidden() {
        win.check(!panel.visible && !panel.mask.item && !panel.contentItem.children[0].item, "retained hidden surface");
    }

    Timer {
        interval: 40
        running: true
        repeat: true
        onTriggered: {
            const panel = win.panel;
            const reveal = panel.contentItem.children[0].item;
            const content = win.find(reveal, item => item._display !== undefined);
            switch (win.stage) {
            case 0:
                win.hidden();
                NotificationService.post("First", false);
                const opening = panel.contentItem.children[0].item;
                const initial = win.find(opening, item => item.swipeDepth !== undefined);
                win.check(initial && !initial.lifted && initial.angle === 0, "first frame must start flat");
                break;
            case 1:
                if (!reveal?.settled || win.find(reveal, item => item.lifted === true)) return;
                win.check(content.implicitHeight === 64 && reveal.height === 84, "initial height");
                win.check(panel.visible && panel.mask.item && win.find(reveal, item => item.blurEnabled === true), "stable mask and blur");
                const single = win.find(content, item => item.notificationId === 1);
                const parked = reveal.parent.x;
                single.dragging = true;
                single.swipeOffset = single.width * 0.24;
                win.check(Math.abs(content.pull - 0.24) < 0.001 &&
                    win.find(reveal, item => item.lifted === true && item.angle > 0), "gesture lifts only banner");
                const face = win.find(reveal, item => item.swipeDepth !== undefined);
                win.check(Math.abs(face.driven - content.pull) < 0.001, "swipe must own settled pose");
                win.check(!win.find(reveal, item => item.blurEnabled === true), "no stationary blur behind a tipped banner");
                win.check(Math.abs(reveal.parent.x - parked - single.swipeOffset) < 0.01, "move the face, not only its clipped text");
                single.swipeOffset = 0;
                single.dragging = false;
                NotificationService.post("Second", true);
                break;
            case 2:
                win.check(content.implicitHeight === 178 && reveal.height === 198, "action row height");
                const stacked = win.find(content, item => item.notificationId === 1);
                stacked.swipeOffset = stacked.width / 4;
                win.check(content.pull === 0, "swiping one row lifted the whole stack");
                stacked.swipeOffset = 0;
                Appearance.densityScale = 1.25;
                win.check(reveal.height === M3Tokens.dp(64) + M3Tokens.dp(104) + 3 * M3Tokens.dp(10), "density mismatch");
                Appearance.densityScale = 0.75;
                Appearance.uiFontScale = 1.5;
                win.check(content.rowHeight(content._display[1]) > M3Tokens.dp(64), "large text clipped");
                Appearance.densityScale = 1;
                Appearance.uiFontScale = 1;
                NotificationService.dismissPopup(1);
                break;
            case 3:
                win.savedHeight = reveal.height;
                win.previousReveal = reveal;
                const action = win.find(content, item => item.accessibleName === "View");
                win.check(action && action.enabled, "missing live action");
                action.Accessible.pressAction();
                win.check(NotificationService.calls === 1, "live action not invoked");
                NotificationService.dismissPopup(2);
                win.check(panel.visible && !panel.mask.item && reveal.presented && reveal.height === win.savedHeight, "blank exit");
                win.check(content.visible && content._display[0].summary === "Second", "snapshot vanished");
                win.check(!content._display[0].labels[0].invoke, "native action retained");
                win.check(!win.find(reveal, item => item.blurEnabled === true), "blur during exit");
                const frozen = win.find(content, item => item.accessibleName === "View");
                win.check(frozen && !frozen.enabled, "retiring action enabled");
                frozen.Accessible.pressAction();
                win.check(NotificationService.calls === 1, "stale action invoked");
                NotificationService.post("Third", false);
                break;
            case 4:
                win.check(reveal === win.previousReveal && content._display[0].summary === "Third", "replacement flicker");
                GlobalStates.screenLocked = true;
                win.hidden();
                NotificationService.post("Private", false);
                GlobalStates.screenLocked = false;
                win.hidden();
                NotificationService.post("Fresh", false);
                break;
            case 5:
                win.check(content._display.length === 1 && content._display[0].summary === "Fresh", "old content resurfaced");
                UiPreferences.dndEnabled = true;
                win.hidden();
                UiPreferences.dndEnabled = false;
                win.hidden();
                NotificationService.post("Quiet", false);
                NotificationService.fullscreen = true;
                win.hidden();
                NotificationService.fullscreen = false;
                win.hidden();
                Appearance.reducedMotion = true;
                NotificationService.post("Final", false);
                break;
            case 6:
                if (!reveal?.settled) return;
                win.check(reveal.fadeOnly && reveal.visualProgress === 1, "reduced motion");
                win.check(!win.find(reveal, item => item.lifted === true), "no depth in reduced motion");
                NotificationService.popupList = [];
                break;
            case 7:
                if (panel.visible) return;
                win.hidden();
                Appearance.reducedMotion = false;
                NotificationService.post("Burst 1", false);
                break;
            case 8:
                NotificationService.post("Burst 2", true);
                break;
            case 9:
                NotificationService.post("Burst 3", false);
                break;
            case 10:
                NotificationService.post("Burst 4", true);
                break;
            case 11:
                if (!reveal?.settled || !win.find(reveal, item => item.blurEnabled === true)) return;
                win.check(!content.inMotion && content._display.length === 3, "burst never settled");
                win.check(content._display.every(row => win.find(content, item =>
                    item.notificationId === row.notificationId && item.opacity === 1)), "dimmed row after displacement");
                NotificationService.popupList = [];
                break;
            case 12:
                if (panel.visible) return;
                win.hidden();
                Qt.exit(0);
            }
            ++win.stage;
        }
    }
    Timer { interval: 6000; running: true; onTriggered: { console.error("timeout", win.stage); Qt.exit(99); } }
}
"""


class NotificationMotionTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
    def test_exit_replacement_and_immediate_suppression(self):
        with TempEnv() as env:
            imports, probe = make_notification_probe(env.home)
            result = subprocess.run(
                [str(QML_RUNNER), "-I", str(imports), str(probe)],
                cwd=env.home, capture_output=True, text=True, timeout=16,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                     "QT_QUICK_CONTROLS_STYLE": "Basic", "QT_ASSUME_STDERR_HAS_CONSOLE": "1"},
            )
            self.assertEqual(result.args, [str(QML_RUNNER), "-I", str(imports), str(probe)])
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for warning in ("Binding loop", "Cannot assign", "Unable to assign", "TypeError", "ReferenceError", "Error:"):
            self.assertNotIn(warning, output)
