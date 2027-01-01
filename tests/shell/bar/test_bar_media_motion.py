"""Load the real media row, popup, M3 controls and seek gestures with a fake player."""

from __future__ import annotations

from pathlib import Path
import shutil
import unittest

from tests.shell.bar.test_bar_motion import bar_tree, run_bar_probe
from tests.shell.ui.test_m3e_controls import QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR


def media_tree(home: Path) -> tuple[Path, Path]:
    imports, bar = bar_tree(home)
    services = imports / "qs/services"
    mpris = imports / "Quickshell/Services/Mpris"
    controls = imports / "qs/ui/m3"
    shutil.copyfile(SHELL_DIR / "ui/m3/ArtworkPlane.qml", controls / "ArtworkPlane.qml")
    _write_qmldir(controls, "qs.ui.m3", list(controls.glob("*.qml")))

    for branch, files in (
        ("components", ("BarAction", "BarIconAction", "CircularProgress")),
        ("widgets", ("Media", "BarMediaPopup", "MediaArtworkResolver", "MediaCaption", "MediaCrossSlideImage")),
    ):
        for name in files:
            path = Path(branch, name + ".qml")
            shutil.copyfile(SHELL_DIR / "plugins/bar" / path, bar / path)

    # The popup's layer-shell window and backdrop are provided by Quickshell
    # in a Niri session. Keep the real lazy loader and all its content here.
    path = bar / "widgets/Media.qml"
    source = path.read_text(encoding="utf-8").replace("root.QsWindow.window", "root.Window.window")
    start = source.index("    Loader {\n        active: root.barMediaPopupVisible")
    path.write_text(source[:start] + source[source.index("    StyledPopup {", start):], encoding="utf-8")
    (bar / "common/StyledPopup.qml").write_text("""import QtQuick
Item {
    property Item hoverTarget
    property bool hoverActivates
    property bool pinnedOpen
    property var widgetBar
    property real barThickness: 36
    property bool active: pinnedOpen
    signal requestClose()
    visible: active
    y: 64
}""", encoding="utf-8")
    (mpris / "MprisPlayer.qml").write_text("""import QtQuick
QtObject {
    property bool isPlaying: true
    property bool canControl: true
    property bool canGoPrevious: true
    property bool canGoNext: true
    property bool canSeek: true
    property string trackTitle: "Index <1>"
    property string trackArtist: "Artist"
    property string trackArtUrl: ""
    property real position: 35
    property real length: 360
    property int uniqueId: 1
    property string dbusName: "test"
    property int skips: 0
    property int plays: 0
    property int positionEvents: 0
    onPositionChanged: ++positionEvents
    function togglePlaying() { isPlaying = !isPlaying; ++plays; }
    function playPause() { togglePlaying(); }
    function previous() { --skips; }
    function next() { ++skips; }
}""", encoding="utf-8")
    for name, body in {
        "GlobalStates": "property bool mediaControlsOpen: false",
        "MediaService": "property var active: null; property var list: []; property var barList: []",
        "VolumeService": "function setSinkVolume(v) { sinkVolume = v; }",
        "ActionGateway": """property int sidebarToggles: 0
            function requestSidebarToggleOnScreen(key, name) { ++sidebarToggles; return true; }
            function requestSidebarToggle(key) { ++sidebarToggles; }""",
        "AvatarService": 'property string avatarUrl: ""',
        "SystemIdentityService": 'property string accountName: "guest"; property string distroName: "Linux"',
    }.items():
        path = services / (name + ".qml")
        source = (path.read_text(encoding="utf-8") if path.exists()
                  else "pragma Singleton\nimport QtQuick\nQtObject {\n}")
        path.write_text(source.rsplit("}", 1)[0] + "\n" + body + "\n}\n", encoding="utf-8")
    shutil.copyfile(SHELL_DIR / "services/MprisController.qml", services / "MprisController.qml")
    for path in (mpris, services, bar / "components", bar / "common"):
        _write_qmldir(path, ".".join(path.relative_to(imports).parts), list(path.glob("*.qml")))
    return imports, bar


class BarMediaMotionTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 runner unavailable")
    def test_player_handoff_pointer_protocol_and_hidden_state(self):
        run_bar_probe(self, "BarMediaProbe.qml", media_tree)
