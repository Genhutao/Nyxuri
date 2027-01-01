"""Lock visuals in an ordinary offscreen window with no PAM or session lock."""
from __future__ import annotations

import os
from pathlib import Path
import shutil
import subprocess
import unittest

from tests.shell.ui.test_m3e_controls import COMMONS_FILES, QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv


def lock_tree(home: Path) -> Path:
    imports = home / "imports"
    qs = imports / "qs"
    lock = qs / "plugins/lock"
    svc = qs / "services"
    svc.mkdir(parents=True)
    for src in [
        *("commons/" + name for name in COMMONS_FILES),
        "ui/BoundaryFeedback.qml", "ui/MaterialShapeCanvas.qml", "ui/MaterialSymbol.qml",
        *("ui/m3/" + name + ".qml" for name in
          ("Label", "Surface", "Elevation", "SpatialAnim", "EffectsAnim", "ColorAnim",
           "StateLayer", "FocusIndicator", "IconButton", "ButtonSurface", "MorphSurface", "LoadingIndicator")),
        *("plugins/lock/" + name + ".qml" for name in
          ("DefaultLockContent", "DefaultLockStatus", "LockContent", "PasswordCapture", "cards/AuthCard")),
    ]:
        (qs / src).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(SHELL_DIR / src, qs / src)
    shutil.copytree(SHELL_DIR / "ui/shapes", qs / "ui/shapes")
    qu = imports / "Quickshell"
    qu.mkdir()
    (qu / "Singleton.qml").write_text(
        "import QtQuick\nQtObject { default property list<QtObject> data }", encoding="utf-8"
    )

    def singleton(path, body):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}\n", encoding="utf-8")

    singleton(qs / "commons/i18n/I18n.qml", 'property string language: "en"\nfunction tr(key){return key;}')
    singleton(svc / "UiPreferences.qml", """
        property bool useTwelveHourClock: true
        function weatherTemperature(c) { return c; }
        function weatherTemperatureSymbol() { return "°C"; }
    """)
    singleton(svc / "WeatherService.qml", """
        property int leases: 0
        property bool hasValidData: true
        property int currentTemperatureC: -28
        property string currentIconName: "cloud"
        property string currentWeatherText: "Cloudy"
        function allocateLeaseId(s) { return s; }
        function acquire(s) { leases++; }
        function release(s) { leases--; }
    """)
    singleton(svc / "KeyboardIndicators.qml", """
        property bool available: true
        property bool numLock: true
        property bool capsLock: false
    """)
    singleton(svc / "NetworkService.qml", """
        property bool connected: false
        property bool available: true
        property string wifiMaterialSymbol: "wifi"
        property string activeConnection: ""
    """)
    singleton(svc / "PowerService.qml", """
        property bool present: true
        property bool charging: false
        property bool full: true
        property bool powerConnected: true
        property real percentage: 1
    """)
    singleton(svc / "MediaService.qml", """
        property QtObject active: QtObject {
            property string trackTitle: "Long title ".repeat(12)
            property bool canGoPrevious: true
            property bool canTogglePlaying: true
            property bool canGoNext: true
            property bool isPlaying: true
            function previous() {}
            function togglePlaying() { isPlaying=!isPlaying; }
            function next() {}
        }
    """)
    singleton(svc / "AvatarService.qml", 'property string avatarUrl: ""')
    singleton(svc / "SystemIdentityService.qml", 'property string accountName: "Nyxuri"')
    singleton(svc / "Paths.qml", 'property string defaultAvatar: ""\nfunction fileUrl(s) { return s; }')
    # Only the central column and status row are exercised in this fixture.
    for kind in ("MediaCard", "LockFetchCard", "WeatherCard", "SystemGrid", "NotificationCard"):
        (lock / "cards" / (kind + ".qml")).write_text("""import QtQuick
Rectangle {
    property real availableHeight
    property int detailLevel
    property bool compact
    property bool veryCompact
    implicitHeight: 64
    color: "#394352"
}""", encoding="utf-8")
    # The Windows bindist may lack Qt5Compat. The mask is tested separately.
    folders = [qu, qs / "commons", qs / "commons/i18n", qs / "ui", qs / "ui/m3", svc, lock, lock / "cards"]
    if os.name == "nt":
        masks = imports / "Qt5Compat/GraphicalEffects"
        masks.mkdir(parents=True)
        (masks / "OpacityMask.qml").write_text(
            "import QtQuick\nItem { property var maskSource; property var source }", encoding="utf-8"
        )
        folders.append(masks)
    for folder in folders:
        name = ".".join(folder.relative_to(imports).parts)
        _write_qmldir(folder, name, list(folder.glob("*.qml")))
    return imports


PROBE = r"""import QtQuick
import QtQuick.Window
import qs.commons
import qs.services
import qs.plugins.lock
import qs.plugins.lock.cards
Window {
    id: win
    width: 1100
    height: 780
    visible: true
    color: "#213044"
    property bool cards: false
    property int step: 0
    property int passes: 0
    property var sizes: [[1100,780],[680,940],[480,510],[410,512],[320,568],[275,294],[940,430],[1120,650]]
    property int sizeIndex: 0
    property real w: 1100
    property real h: 780

    QtObject {
        id: sample
        property string currentText: ""
        property bool authRevealed: false
        property bool showFailure: false
        property bool unlockInProgress: false
        signal unlockFailed()
        signal shouldReFocus()
        function tryUnlock() { throw Error("unexpected action"); }
    }
    Item {
        width: win.w
        height: win.h
        DefaultLockContent {
            id: clock
            anchors.fill: parent
            context: sample
            visible: !win.cards
            active: visible
        }
        LockContent {
            id: content
            anchors.fill: parent
            context: sample
            screenHeight: win.h / 0.7
            visible: win.cards
        }
    }

    function child(node, type) {
        for (const item of node.children) {
            if (String(item).startsWith(type))
                return item;
            const found=child(item,type);
            if (found) return found;
        }
        return null;
    }
    function check(condition, message) {
        if (!condition)
            throw Error(message + " step " + step + " at " + w + " x " + h);
        ++passes;
    }
    function run() {
        const status=child(clock,"DefaultLockStatus");
        const pill=child(content,"AuthCard");
        check(status && pill,"components");
        if (step===0) {
            check(WeatherService.leases===1, "one weather lease");
            clock.forceAuthFocus();
            check(child(clock,"PasswordCapture").activeFocus,"visual input focused");
            const control=child(status,"MediaButton") || child(status,"IconButton");
            check(control && !control.activeFocusOnTab,"media controls keep focus");
            Appearance.uiFontScale=1.5;
            Appearance.densityScale=1.25;
            Appearance.cornerRadiusScale=1.65;
            Appearance.reducedMotion=true;
        } else if (step===1) {
            check(!clock.travel,"motion reduction");
            sample.authRevealed=true;
            sample.currentText="•".repeat(48);
            sample.unlockFailed();
            check(clock.authOffset===0 && clock.authScale===1,"no auth zoom or slide");
        } else if (step===2) {
            win.w=sizes[sizeIndex][0];win.h=sizes[sizeIndex][1];
        } else if (step===3) {
            check(status.implicitWidth<=status.availableWidth+1, "status "+status.implicitWidth+" > "+status.availableWidth);
            win.cards=true;
            content.forceAuthFocus();
        } else if (step===4) {
            const pos=pill.mapToItem(content,0,0);
            check(pos.x>=-1 && pos.y>=-1 && pos.x+pill.width<=w+1 && pos.y+pill.height<=h+1,
                  "pill outside "+[pos.x,pos.y,pill.width,pill.height]);
            const digits=child(content,"QQuickRowLayout");
            if (digits && digits.visible) {
                const p=digits.mapToItem(content,0,0);
                check(p.x>=-1 && p.x+digits.implicitWidth*digits.scale<=w+1,"time fits");
            }
            check(!pill.motion && !pill.travel && pill.hasText,"dots in reduced mode");
            check(child(pill,"PasswordCapture").activeFocus,"card focus");
            check(WeatherService.leases===0,"idle weather released");
            win.cards=false;
            if (++sizeIndex<sizes.length) {
                step=2;
                return;
            }
        } else if (step===5) {
            Appearance.reducedMotion=false;
            Appearance.densityScale=0.75;
            Appearance.uiFontScale=0.8;
            sample.currentText="";
            sample.authRevealed=false;
            sample.unlockInProgress=true;
        } else if (step===6) {
            sample.unlockInProgress=false;
            win.cards=true;
            sample.currentText="•".repeat(64);
        } else if (step===7) {
            check(pill.motion && pill.travel && pill.hasText,"standard card motion");
            sample.currentText="";
        } else if (step===8) {
            check(!pill.hasText && !pill.busy,"idle");
            check(passes>60,"coverage");
            Qt.exit(0);
        }
        ++step;
    }
    Timer {
        interval: 95
        running: true
        repeat: true
        onTriggered: {
            try { win.run(); } catch (e) { console.error(String(e)); Qt.exit(2); }
        }
    }
}
"""


class LockFeedback(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "requires the optional Qt 6 QML runner")
    def test_density_narrow_screens_and_focus(self):
        with TempEnv() as env:
            imports = lock_tree(env.home)
            probe = env.home / "visual.qml"
            probe.write_text(PROBE, encoding="utf-8")
            cmd = [str(QML_RUNNER), "-I", str(imports), str(probe)]
            result = subprocess.run(
                cmd, cwd=env.home, capture_output=True, text=True, timeout=20,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                     "QML_IMPORT_PATH": str(imports), "QT_ASSUME_STDERR_HAS_CONSOLE": "1"},
            )
            self.assertEqual(result.args, [str(QML_RUNNER), "-I", str(imports), str(probe)])
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            for warning in ("Binding loop", "Cannot assign", "Unable to assign", "TypeError", "ReferenceError",
                            "Error:", "Cannot read", "detected for property", "invalid context", "QML Row:"):
                self.assertNotIn(warning, output)
