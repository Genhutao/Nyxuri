"""Exercise the desktop's real input plane, collision solver and spatial face in Qt."""
import os
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.shell.sidebars.test_spatial_clock import make_clock_probe
from tests.shell.ui.test_m3e_controls import QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv


def make_desktop_probe(home: Path) -> tuple[Path, Path]:
    imports, probe = make_clock_probe(home)
    qs = imports / "qs"
    svc = qs / "services"
    for rel in (
        "commons/cards/SystemCardGridGuides.qml", "ui/m3/EffectsAnim.qml",
        "ui/m3/StateLayer.qml", "ui/m3/FocusIndicator.qml",
        "ui/StyledMenu.qml", "ui/StyledMenuItem.qml", "ui/StyledText.qml", "ui/MaterialSymbol.qml",
        "plugins/desktopcards/DesktopCard.qml", "plugins/desktopcards/DesktopCardRelief.qml",
        "plugins/desktopcards/DesktopCardGridOverlay.qml", "plugins/desktopcards/DesktopCardCanvas.qml",
        "plugins/desktopcards/DesktopCardLayout.js",
    ):
        (qs / rel).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(SHELL_DIR / rel, qs / rel)

    def singleton(path: Path, body: str) -> None:
        path.write_text("pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}\n", encoding="utf-8")

    singleton(imports / "Quickshell/Quickshell.qml", 'property var screens: [{name:"A"}, {name:"B"}]')
    singleton(svc / "GlobalStates.qml", "property bool screenLocked: false")
    singleton(svc / "CompositorDriver.qml", "property var fullscreenOutputs: ({})")
    singleton(svc / "Battery.qml", "property bool isLowAndNotCharging: false; property bool isPluggedIn: false")
    singleton(svc / "PersonalizationConfig.qml", """
        property bool desktopCardGridSnapEnabled: true
        property bool desktopCardGridVisibleWhileDragging: false
    """)
    singleton(svc / "SystemCardDragSession.qml", """
        property bool presentationActive: false
        property bool visualHandoffPending: false
        property bool transferCommitted: false
        property string screenName: "A"
        property string tileId: "time"
        property real ghostX: 0; property real ghostY: 0
        property real ghostWidth: 0; property real ghostHeight: 0
        property var presentationGhostRect: ({valid: false})
        signal handoffCheckRequested(string tileId)
    """)
    # The content router normally imports M3Shapes. Keep the real spatial
    # clock and give the managed network surface an edge-to-edge click target.
    (svc / "cards/SystemCardContent.qml").write_text("""import QtQuick
import qs.commons
Item {
    id: content
    required property string tileId
    property bool active: false
    property bool useShellManagedSurface: false
    readonly property bool shellManagedSurface: useShellManagedSurface && tileId === "network"
    property int clicks: 0
    Loader {
        anchors.fill: parent
        active: content.tileId === "time"
        sourceComponent: SystemClockCard { active: content.active }
    }
    Rectangle {
        anchors.fill: parent
        visible: content.shellManagedSurface
        color: Appearance.m3colors.m3primaryContainer
        radius: Appearance.rounding.extraLarge
        MouseArea {
            anchors.fill: parent
            onClicked: ++content.clicks
        }
    }
}
""", encoding="utf-8")

    for folder in (imports / "Quickshell", qs / "commons/cards", qs / "ui", qs / "ui/m3", svc, svc / "cards"):
        _write_qmldir(folder, ".".join(folder.relative_to(imports).parts), list(folder.glob("*.qml")))
    shutil.copyfile(Path(__file__).with_name("DesktopCardMotionProbe.qml"), probe)
    return imports, probe


def make_host_probe(home: Path) -> tuple[Path, Path]:
    imports, probe = make_desktop_probe(home)
    qs = imports / "qs"
    quickshell = imports / "Quickshell"
    plugin = qs / "plugins/desktopcards"
    for rel in ("plugins/desktopcards/DesktopPresentationService.qml", "plugins/desktopcards/qmldir",
                "commons/WallpaperSource.js", "commons/ZenPalette.js"):
        shutil.copyfile(SHELL_DIR / rel, qs / rel)

    # Preserve host scheduling, loading, layout and all signal handlers.
    # Only layer-shell's attached properties and output anchors need a Qt shim.
    host = (SHELL_DIR / "plugins/desktopcards/DesktopCardHost.qml").read_text(encoding="utf-8")
    host = "\n".join(line for line in host.splitlines() if line != "import Quickshell.Wayland"
                     and not line.strip().startswith("WlrLayershell."))
    (plugin / "DesktopCardHost.qml").write_text(host.replace("anchors {", "edges {", 1), encoding="utf-8")
    (quickshell / "Variants.qml").write_text("import QtQuick\nRepeater {}", encoding="utf-8")
    (quickshell / "PanelWindow.qml").write_text("""import QtQuick
Rectangle {
    width: 960; height: 640
    property var screen
    property int exclusiveZone
    property QtObject mask
    component Edges: QtObject {
        property bool top; property bool bottom; property bool left; property bool right
    }
    property Edges edges: Edges {}
}
""", encoding="utf-8")
    (quickshell / "Region.qml").write_text(
        "import QtQuick\nQtObject { property Item item; default property list<QtObject> regions }", encoding="utf-8"
    )
    (qs / "ui/CompositorBlurRegion.qml").write_text("""import QtQuick
QtObject {
    property var targetWindow; property var backgroundItem; property var additionalBackgroundItems
    property var subtractedBackgroundItems; property real radius
}
""", encoding="utf-8")
    svc = qs / "services"
    (svc / "ActionGateway.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject { property var sceneHost: null }", encoding="utf-8"
    )
    (svc / "PopupInputRegionService.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject { function itemForWindow(win) { return null; } }", encoding="utf-8"
    )
    for folder in (quickshell, qs / "ui", svc):
        _write_qmldir(folder, ".".join(folder.relative_to(imports).parts), list(folder.glob("*.qml")))
    shutil.copyfile(Path(__file__).with_name("DesktopCardHostProbe.qml"), probe)
    return imports, probe


@unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
class DesktopCardMotion(unittest.TestCase):
    def test_real_pointer_drag_and_feedback_lifecycle(self):
        self._run_probe(make_desktop_probe)

    def test_host_retirement_and_layout_mode_change(self):
        self._run_probe(make_host_probe)

    def _run_probe(self, prepare):
        with TempEnv() as env:
            imports, probe = prepare(env.home)
            cmd = [str(QML_RUNNER), "-I", str(imports), str(probe)]
            result = subprocess.run(
                cmd, cwd=env.home, capture_output=True, timeout=20, text=True, encoding="utf-8",
                # Sample an actual intermediate angle even if the VM skips a vsync.
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                     "QSG_FIXED_ANIMATION_STEP": "1"},
            )
            self.assertEqual(result.args, cmd)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for warning in ("TypeError", "ReferenceError", "Binding loop", "Cannot assign", "Unable to assign",
                        "invalid context", "Error:", "is not a function"):
            self.assertNotIn(warning, output)
