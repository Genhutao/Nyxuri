"""Exercise bar projection, hover, pointer grabs and motion gates in an isolated Qt tree."""

from __future__ import annotations

import os
from pathlib import Path
import shutil
import subprocess
import unittest

from tests.shell.bar.test_island_motion import BAR, island_tree
from tests.shell.ui.test_m3e_controls import M3_FILES, QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv


def bar_tree(home: Path) -> tuple[Path, Path]:
    imports, island = island_tree(home)
    bar = island.parent

    def write(name, text):
        path = imports / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def register(name):
        path = imports / name
        _write_qmldir(path, name.replace("/", "."), list(path.glob("*.qml")))

    for branch, names in (
        ("commons", ("ColorUtils.qml", "Resources.qml")),
        ("services", ("ApplicationIcon.qml",)),
        ("ui", ("ThemeIcon.qml",)),
        ("ui/m3", M3_FILES),
        ("plugins/bar/common", ("BarWidgetFiles.js", "BarHoverPill.qml", "BarEdgeSlide.qml", "Box.qml", "ButtonMouseArea.qml",
                                "Circle.qml", "ClippedOutlineCircularProgress.qml", "Colorizer.qml", "FadeLoader.qml",
                                "StyledRectangle.qml")),
        ("plugins/bar/host", ("BarCapsule.qml", "BarGroupHighlight.qml", "BarPalette.js")),
        ("plugins/bar/widgets", ("AnimatedTabIndexPair.qml", "AtomicBarPillWidget.qml", "WorkspaceSlots.js",
                                 "Workspaces.qml", "WorkspacesAlt.qml")),
    ):
        dest = imports / "qs" / branch
        dest.mkdir(exist_ok=True, parents=True)
        for name in names:
            shutil.copyfile(SHELL_DIR / branch / name, dest / name)
        if branch in ("commons", "ui/m3"):
            register("qs/" + branch)

    # Stand in for the native attached window and compositor only.
    path = bar / "widgets/Workspaces.qml"
    path.write_text(path.read_text(encoding="utf-8").replace(
        "root.QsWindow.window?.screen?.name", "root.Window.window?.outputName"
    ), encoding="utf-8")
    write("Quickshell/Widgets/IconImage.qml", """import QtQuick
Item { property string source; property int implicitSize; implicitWidth: implicitSize; implicitHeight: implicitSize }""")
    register("Quickshell/Widgets")
    write("qs/ui/PopupToolTip.qml", """import QtQuick
Item { property string text; property bool extraVisibleCondition; visible: false }""")
    register("qs/ui")
    write("qs/plugins/bar/widgets/FixturePill.qml", """import QtQuick
import qs.services
AtomicBarPillWidget {
    widgetId: "volume"
    icon: "volume_up"
    onActivated: CompositorDriver.taps++
}""")
    write("qs/plugins/bar/common/BarWidgetActions.qml", """pragma Singleton
import QtQuick
QtObject {
    function dispatchMouse(id, entry, button) { return false; }
    function axisForButton(button) { return button === Qt.LeftButton ? "clickAction" : "middleClickAction"; }
}""")
    register("qs/plugins/bar/common")

    for service, body in {
        "CompositorDriver": """property var windows: []
            property var workspaceList: []
            property int lastFocus: -1
            property int taps: 0
            property int overview: 0
            property int shifts: 0
            function focusWorkspaceById(id) { lastFocus = id; }
            function focusWorkspaceOnOutput(output, number) { lastFocus = -number; }
            function focusWorkspaceUp() { --shifts; }
            function focusWorkspaceDown() { ++shifts; }
            function toggleOverview() { ++overview; }""",
        "ApplicationService": """property int requests: 0
            function findById(id) {
                requests = 1;
                if (id === "org.nyxuri.Settings")
                    return {id, name:"Settings", icon:"", symbol:"settings"};
                return id === "Delta" ? null : {id, name:id, icon:id, actions:[{id:"edit",name:"Edit"}]};
            }
            function iconSource(id) { return String(id); }""",
        "IconThemeService": """property var available: ({})
            function resolveFileIcons(names) { return names.map(n => available[n]).filter(Boolean); }""",
        "GlobalStates": "property bool superDown: false",
        "PersonalizationConfig": """function capsuleMembers(entry) { return entry.members || []; }
            function resolvedBarWidgetPadding(material, axes) { return 6; }
            function resolvedBarSpacing(vertical, axes) { return 6; }
            function barWidgetOutlineWidth(base, axes) { return 0; }
            function barWidgetOutlineColor(c, axes) { return c; }""",
        "BarWidgetRegistry": """property int revision: 1
            function sourceUrl(id) { return Qt.resolvedUrl("../plugins/bar/widgets/FixturePill.qml"); }""",
        "BarClickActions": 'function option(id, entry, key) { return "none"; }',
    }.items():
        path = imports / "qs/services" / (service + ".qml")
        source = (path.read_text(encoding="utf-8") if path.exists()
                  else "pragma Singleton\nimport QtQuick\nQtObject {\n}")
        path.write_text(source.rsplit("}", 1)[0] + "\n" + body + "\n}\n", encoding="utf-8")
    register("qs/services")
    return imports, bar


def run_bar_probe(case, fixture, prepare=bar_tree):
    with TempEnv() as env:
        imports, bar = prepare(env.home)
        probe = bar / fixture
        shutil.copyfile(Path(__file__).with_name(fixture), probe)
        args = [str(QML_RUNNER), "-I", str(imports), str(probe)]
        result = subprocess.run(
            args, env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software"},
            cwd=env.home, timeout=20, text=True, capture_output=True,
        )
        case.assertEqual(result.args, [str(QML_RUNNER), "-I", str(imports), str(probe)])
    output = result.stdout + result.stderr
    case.assertEqual(result.returncode, 0, output)
    for message in ("ReferenceError", "Binding loop", "TypeError", "Cannot assign", "Unable to assign",
                    "QML GridLayout", "Detected recursive rearrange", "Unsuitable arguments passed"):
        case.assertNotIn(message, output)


class BarMotionTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 runner unavailable")
    def test_real_controls_with_pointer_and_output_changes(self):
        run_bar_probe(self, "BarMotionProbe.qml")

    @unittest.skipUnless(shutil.which("node"), "node unavailable")
    def test_workspace_projection_and_later_pages(self):
        with TempEnv() as env:
            script = env.home / "slots.js"
            source = (BAR / "widgets/WorkspaceSlots.js").read_text(encoding="utf-8").removeprefix(".pragma library")
            script.write_text(source + """
const assert = require("node:assert/strict");
const list = [7, 4, 1, 9, 2, 5, 8].map(idx => ({output:"A", idx, id:100 + idx, isActive:idx === 7}));
const windows = [4, 1, 5, 8, 9].map(idx => ({workspaceId:100 + idx, appId:"first"}));
list.push({output:"B", idx:1, id:201, isActive:true}, null);
windows.push(null, {workspaceId:104, appId:"second", isFocused:true}, {workspaceId:104, appId:"last"});
const a = forOutput(list, "A");
const b = forOutput(list, "B");
const apps = byWorkspace(windows);
assert.equal(a.active, 7);
assert.equal(a.last, 9);
assert.deepEqual(a.numbers, [1, 2, 4, 5, 7, 8, 9]);
assert.equal(apps[104].appId, "second");
assert.deepEqual(occupiedPage(a, apps, 3), [7, 8, 9]);
assert.deepEqual(occupiedPage(a, apps, 1), [7]);
assert.deepEqual(occupiedPage(b, apps, 3), [1]);
assert.deepEqual(occupiedPage(forOutput([], "B"), {}, 3), [1]);
""", encoding="utf-8")
            args = ["node", str(script)]
            result = subprocess.run(args, cwd=env.home, capture_output=True, text=True, timeout=10)
            self.assertEqual(result.args, ["node", str(script)])
            self.assertEqual(result.returncode, 0, result.stderr)
