"""Exercise real bar menu and app-panel delegates with isolated compositor and D-Bus fixtures."""

from __future__ import annotations

from pathlib import Path
import shutil
import unittest

from tests.shell.bar.test_bar_media_motion import media_tree
from tests.shell.bar.test_bar_motion import run_bar_probe
from tests.shell.ui.test_m3e_controls import QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR


def tray_tree(home: Path) -> tuple[Path, Path]:
    imports, bar = media_tree(home)
    qs = imports / "Quickshell"
    ui = imports / "qs/ui"
    services = imports / "qs/services"

    def component(folder, name, source):
        (folder / (name + ".qml")).write_text("import QtQuick\n" + source, encoding="utf-8")

    for name in ("StyledFlickable", "StyledScrollBar", "WheelScrollController", "StyledRectangularShadow",
                 "PointerRelief", "m3/RevealContainer"):
        shutil.copyfile(SHELL_DIR / ("ui/" + name + ".qml"), ui / (name + ".qml"))
    for name in ("SysTrayMenu.qml", "SysTrayMenuEntry.qml", "DocktoPanel.qml", "PanelModel.js",
                 "ActiveWindow.qml", "Taskbar.qml"):
        shutil.copyfile(SHELL_DIR / "plugins/bar/widgets" / name, bar / "widgets" / name)
    for name in ("DocktoPanel.qml", "ActiveWindow.qml", "Taskbar.qml"):
        path = bar / "widgets" / name
        path.write_text(path.read_text(encoding="utf-8").replace(
            "root.QsWindow.window", "root.Window.window"), encoding="utf-8")
    path = bar / "widgets/SysTrayMenu.qml"
    source = path.read_text(encoding="utf-8")
    start = source.index("    PanelWindow {")
    # The real window manager supplies an outside-click backdrop and a
    # QsObjectModel. The fake menu exposes its entries as a JS array.
    source = source[:start] + source[source.index("\n    MouseArea {", start):]
    path.write_text(source.replace("menuOpener.children?.values", "menuOpener.children"), encoding="utf-8")
    component(qs, "QsMenuHandle", "QtObject { property var entries: [] }")
    component(qs, "QsMenuEntry", """QsMenuHandle {
        property string text
        property string icon
        property int buttonType: 0
        property int checkState: Qt.Unchecked
        property bool enabled: true
        property bool isSeparator: false
        property bool hasChildren: entries.length > 0
        property int hits: 0
        function triggered() { ++hits; }
    }""")
    component(qs, "QsMenuOpener", """QtObject {
        property QsMenuHandle menu
        property var children: menu?.entries ?? []
    }""")
    component(qs, "QsMenuButtonType", "QtObject { enum ButtonType { None, CheckBox, RadioButton } }")
    component(qs, "Edges", "QtObject { enum Side { Top, Left, Bottom, Right } }")
    component(qs, "PopupAdjustment", "QtObject { enum Slide { SlideX, SlideY } }")
    component(qs, "Region", "QtObject { property Item item }")
    component(qs, "PopupAnchor", """QtObject {
            property var window
            property Item item
            property int gravity
            property int edges
            property int adjustment
    }""")
    component(qs, "PopupWindow", """Item {
        visible: false
        property color color
        property bool grabFocus
        property var mask
        property var screen: ({width:680,height:400})
        property PopupAnchor anchor: PopupAnchor {}
    }""")
    component(qs / "Widgets", "IconImage", """Item {
        property int implicitSize
        property string source
        property bool asynchronous
        property bool mipmap
        implicitWidth: implicitSize
        implicitHeight: implicitSize
    }""")
    for name, body in {
        "GlobalStates": "property int activeContextMenuCount: 0",
        "CompositorDriver": """property bool available: true
            property var focusedWindow: null
            property var requests: []
            property var closed: []
            function activeWorkspaceForOutput(name) { return {id:1, idx:1}; }
            function windowsForWorkspace(id) { return windows; }
            function focusWindow(id) { requests = requests.concat(id); return true; }
            function closeWindow(id) { closed = closed.concat(id); return true; }""",
        "DockPinned": """property var pinned: ["alpha", "beta", "gamma"]
            property int writes: 0
            property string lastPin
            function setPinnedIds(ids) { pinned = ids; ++writes; }
            function toggle(id) { lastPin = id; }""",
        "ApplicationService": """property string lastApp
            property string lastAction
            function launchApplication(entry) { lastApp = entry.id; }
            function launchApplicationAction(id, action) { lastAction = action; }""",
        "TrayService": """property string pin
            function isPinned(id) { return pin === id; }
            function togglePin(id) { pin = id; }""",
    }.items():
        path = services / (name + ".qml")
        source = (path.read_text(encoding="utf-8") if path.exists()
                  else "pragma Singleton\nimport QtQuick\nQtObject {\n}")
        path.write_text(source.rsplit("}", 1)[0] + "\n" + body + "\n}\n", encoding="utf-8")

    for path in (qs, qs / "Widgets", services, ui, ui / "m3"):
        _write_qmldir(path, ".".join(path.relative_to(imports).parts), list(path.glob("*.qml")))
    return imports, bar


class TrayMotionTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 runner unavailable")
    def test_tray_and_panel_keyboard_pointer_and_reversal(self):
        run_bar_probe(self, "BarTrayProbe.qml", tray_tree)
