"""Pointer projection on the real Dock list, launcher grids and wallpaper reel."""

from __future__ import annotations

import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest

from tests.shell.runtime.test_surface_motion import DOCK, surface_probe
from tests.shell.ui.test_m3e_controls import M3_FILES, QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv


def projection_tree(home: Path, fixture: str = "SurfaceProjectionProbe.qml") -> tuple[Path, Path]:
    tree, _ = surface_probe(home)
    ui = tree / "qs/ui"
    services = tree / "qs/services"
    launcher = home / "launcher"
    base = SHELL_DIR / "plugins/launcher"

    def write(path, text):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def append(path, text):
        write(path, path.read_text(encoding="utf-8").rsplit("}", 1)[0] + text + "\n}\n")

    # Leave native services, the popup window and the unused GPU mask to the
    # fixture. All delegates, input handlers and transforms run in Qt.
    mask = tree / "Qt5Compat/GraphicalEffects"
    write(mask / "OpacityMask.qml", "import QtQuick\nShaderEffect { property var maskSource }")
    for name in ("StyledRectangularShadow.qml", "MaterialShapeCanvas.qml", "m3/ArtworkPlane.qml"):
        shutil.copyfile(SHELL_DIR / "ui" / name, ui / name)
    for name in M3_FILES:
        shutil.copyfile(SHELL_DIR / "ui/m3" / name, ui / "m3" / name)
    shutil.copytree(SHELL_DIR / "ui/shapes", ui / "shapes")
    for service, body in {
        "StateProjection": "function isEnabled(id) { return id === 'dock'; }",
        "PersonalizationConfig": """property int spotlightGridColumns: 3
            property int spotlightIconSize: 52
            property real spotlightOpacity: 1
            property real shellBackgroundOpacity: 1""",
        "ActionGateway": "property var wallpaperHost: null",
    }.items():
        write(services / f"{service}.qml", "pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}")
    append(services / "ApplicationService.qml", """
    property var spaceApplication: ({id:"Spacer"})
    property var smallSpaceApplication: ({id:"SmallSpacer"})""")
    for path in (ui, ui / "m3", services, mask):
        _write_qmldir(path, ".".join(path.relative_to(tree).parts), list(path.glob("*.qml")))

    for name in ("LauncherState.qml", "SpotlightAppDrag.qml", "SpotlightStyle.qml", "views/AppGridView.qml",
                 "views/AppIconFold.qml", "views/CaelestiaResultList.qml",
                 "SearchText.js", "views/SearchHighlight.js", "FileThemeIcon.qml", "views/ExpressiveListItem.qml",
                 "views/WallpaperGridView.qml", "views/ResultArrival.qml", "edge/EdgeWallpaperItem.qml",
                 "edge/EdgeWallpaperList.qml"):
        (launcher / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(base / name, launcher / name)
    write(launcher / "qmldir", "singleton LauncherState 1.0 LauncherState.qml\n")
    append(home / "DockService.qml", """
    property bool enabled: true
    property bool enableDragReorder: true
    property string launched: ""
    property string reordered: ""
    property var dockItems: ["A","B","C","D","E"].map(id => ({key:id, desktopId:id, name:id, icon:id}))
    function reorderApps(from, to) { reordered = from + ":" + to; return true; }
    function launch(key) { launched = key; }""")
    apps = (DOCK / "DockApps.qml").read_text(encoding="utf-8")
    write(home / "DockApps.qml", re.sub(r"model: ScriptModel \{[^}]+values: ([^\n]+)\s+\}",
          r"model: \1", apps))
    shutil.copyfile(DOCK / "DockPager.qml", home / "DockPager.qml")
    write(home / "DockContextMenu.qml", """import QtQuick
Item {
    property Item anchorItem
    property bool anchorHovered
    property bool active: false
    property var model
    function close() { active = false; }
    function requestOpen() { active = true; }
    function updateAnchor() {}
}
""")
    shutil.copyfile(DOCK / "DockFloatBackground.qml", home / "DockFloatBackground.qml")
    probe = home / fixture
    shutil.copyfile(Path(__file__).with_name(probe.name), probe)
    return tree, probe


@unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 runner unavailable")
class SurfaceProjectionTest(unittest.TestCase):
    def run_probe(self, fixture):
        with TempEnv() as env:
            tree, probe = projection_tree(env.home, fixture)
            args = [str(QML_RUNNER), "-I", str(tree), str(probe)]
            result = subprocess.run(
                args, env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software"},
                cwd=env.home, timeout=20, text=True, capture_output=True,
            )
            self.assertEqual(result.args, [str(QML_RUNNER), "-I", str(tree), str(probe)])
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for message in ("ReferenceError", "Binding loop", "TypeError", "Cannot assign", "Unable to assign",
                        "is not a function", "Error:", "Cannot anchor"):
            self.assertNotIn(message, output)

    def test_pointer_reversals_flat_mode_and_idle_release(self):
        self.run_probe("SurfaceProjectionProbe.qml")

    def test_app_fold_landing_input_and_fallbacks(self):
        self.run_probe("LauncherFoldProbe.qml")
