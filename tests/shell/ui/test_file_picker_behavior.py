"""Exercise real M3 controls with a virtual model and a temporary directory."""
import os
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.shell.ui.test_m3e_controls import COMMONS_FILES, M3_FILES, QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv


def _picker_imports(home: Path, *, virtual_files: bool = True) -> Path:
    imports = home / "imports"
    qs = imports / "qs"
    for src in [
        *(SHELL_DIR / "commons" / name for name in COMMONS_FILES),
        *(SHELL_DIR / "ui/m3" / name for name in M3_FILES),
        *(SHELL_DIR / "ui" / (name + ".qml") for name in (
            "MaterialSymbol", "StyledGridView", "StyledFlickable", "StyledScrollBar",
            "WheelScrollController", "WallpaperActions", "PointerRelief",
        )),
        *(SHELL_DIR / "services").glob("FilePicker*.qml"),
        SHELL_DIR / "services/FilePickerMath.js",
    ]:
        target = qs / src.relative_to(SHELL_DIR)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, target)

    def stub(name, body, singleton=False):
        file = imports / (name + ".qml")
        file.parent.mkdir(parents=True, exist_ok=True)
        if singleton:
            body = "pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}"
        file.write_text(body + "\n", encoding="utf-8")

    stub("Quickshell/Singleton", "import QtQuick\nQtObject {}")
    stub("Quickshell/FloatingWindow", """import QtQuick
Window {
    property var parentWindow
    property int implicitWidth
    property int implicitHeight
    property size minimumSize
    signal closed
}""")
    stub("Quickshell/Wayland/ToplevelManager", "property var toplevels: ({values: []})", True)
    stub("QtCore/StandardPaths", """
        enum Location { HomeLocation, DesktopLocation, DocumentsLocation, MusicLocation, PicturesLocation,
                        MoviesLocation, DownloadLocation }
        function writableLocation(i) { return i ? "/fixture/home/place" + i : "/fixture/home" }
    """, True)
    stub("Qt5Compat/GraphicalEffects/OpacityMask", "import QtQuick\nItem {property var maskSource}")
    if virtual_files:
        stub("Qt/labs/folderlistmodel/FolderListModel", """import QtQuick
ListModel {
    enum Order { Name }
    enum State { Loading, Ready }
    property int status: FolderListModel.Ready
    property url folder
    property url rootFolder
    property bool showDirs
    property bool showFiles
    property bool showDirsFirst
    property bool showDotAndDotDot
    property bool showHidden
    property bool caseSensitive
    property var nameFilters
    property int sortField
    function row(i) {
        const name=i===0 ? "album" : i===1 ? "<b>plain</b>.txt" : "long-name-for-elision-"+i+".txt";
        const parent=decodeURIComponent(folder.toString().substring(7));
        return { fileName:name, filePath:parent+"/"+name, fileIsDir:i===0 };
    }
    function get(i,key) { return row(i)[key]; }
    onFolderChanged: {
        clear();
        if (folder.toString().startsWith("file:"))
            for (let i=0;i<80;++i) append(row(i));
    }
}""")
    stub("qs/ui/PopupToolTip", """import QtQuick
Item { property bool extraVisibleCondition; property string text; property int textFormat }""")
    stub("qs/ui/CompositorBlurRegion", "import QtQuick\nItem { property var targetWindow; property var backgroundItem }")
    stub("qs/services/BlurService", "function backgroundColor(value) {return value;}", True)
    stub("qs/services/ShellStartupService", """
        function registerQmlResource(name,kind,item) {}
        function unregisterQmlResource(name,kind,item) {}
    """, True)
    stub("qs/commons/i18n/I18n", "property int revision: 0; function tr(key,context) {return key;}", True)
    for folder in {file.parent for file in imports.rglob("*.qml")}:
        _write_qmldir(folder, ".".join(folder.relative_to(imports).parts), list(folder.glob("*.qml")))
    return imports


def make_picker_probe(home: Path) -> tuple[Path, Path]:
    imports = _picker_imports(home)
    probe = home / "Probe.qml"
    probe.write_text("""import QtQuick
import qs.commons
import qs.services
import qs.ui

FilePickerWindow {
    id: root
    width: 920
    height: 600
    property int stage: 0
    property var acceptedRows: []
    property int cancellations: 0
    onAccepted: (path,directory) => acceptedRows.push([path,directory])
    onRejected: ++cancellations
    WallpaperActions {
        id: overlay
        width: 252; height: 140; z: 5
        anchors.centerIn: parent
        visible: false
    }

    function key(code) {
        const event={key:code,modifiers:0,accepted:false};
        fileGridView.moveByKey(event);
        return event.accepted;
    }
    function captionFits(tile, row) {
        if (!tile) return false;
        const caption=Array.from(tile.children).find(child => child.text===tile.fileName);
        return !!caption && caption.textFormat===Text.PlainText && caption.width>0 && caption.y>=0
            && caption.y+caption.height<=tile.height
            && (row ? Math.abs(caption.y-(tile.height-caption.height)/2)<=1 : caption.y>tile.height/2);
    }
    function check() {
        const grid=fileGridView;
        switch (stage++) {
        case 0:
            if (folderModel || grid.model) return 20;
            Appearance.reducedMotion=true;
            openAt("/fixture/home");
            break;
        case 1:
            if (!grid.currentItem || grid.count!==80 || grid.cacheBuffer!==0) return 1;
            if (fileGridInset!==10 || fileGridContainerRadius!==23 || fileGridRadius!==13
                || grid.currentItem.previewRadius!==17 || grid.useMask) return 2;
            if (!key(Qt.Key_Home) || !selectedIsDir || selectionValid) return 3;
            handleReturn();
            if (currentPath!=="/fixture/home/album" || hasSelection || !visible) return 4;
            beginPathEditing();
            break;
        case 2:
            if (!pathEditing) return 5;
            pathDraft="/fixture/other";
            beginPathEditing();
            if (pathDraft!=="/fixture/other") return 16;
            handleEscape();
            if (pathEditing || pathDraft!==currentPath || cancellations!==0) return 6;
            width=360; height=320;
            Appearance.densityScale=0.75;
            Appearance.uiFontScale=1.5;
            Appearance.cornerRadiusScale=2;
            break;
        case 3:
            if (!narrow || !shortLayout || grid.width<=0 || grid.height<=0 || grid.columns<1) return 7;
            if (fileGridInset!==8 || fileGridContainerRadius!==46 || fileGridRadius!==38) return 8;
            if (!key(Qt.Key_End) || !selectionValid || grid.currentIndex!==79) return 9;
            handleReturn();
            acceptSelection();
            if (visible || acceptedRows.length!==1 || acceptedRows[0][1] || !acceptedRows[0][0].endsWith("79.txt")) return 10;
            selectionMode=FilePickerWindow.Folders;
            allowCurrentFolderSelection=true;
            openAt("/fixture/home");
            setHiddenFilesVisible(true);
            break;
        case 4:
            if (!showHiddenFiles || !_folderModelAttached || !currentFolderIsSelection) return 11;
            handleReturn();
            acceptSelection();
            if (acceptedRows.length!==2 || !acceptedRows[1][1] || acceptedRows[1][0]!=="/fixture/home") return 12;
            openAt("/fixture/home");
            Appearance.motionSpeedScale=0.25;
            Appearance.reducedMotion=false;
            overlay.visible=true;
            break;
        case 5:
            overlay.forceActiveFocus(Qt.TabFocusReason);
            Appearance.reducedMotion=true;
            if (!overlay.revealed || !Array.from(overlay.children).some(item => item.opacity===1)) return 13;
            overlay.actionsEnabled=false;
            if (overlay.revealed || Array.from(overlay.children).some(item => item.opacity>0)) return 14;
            overlay.visible=false;
            Appearance.densityScale=1.25;
            Appearance.globalBorderEnabled=true;
            key(Qt.Key_Home);
            key(Qt.Key_Right);
            break;
        case 6:
            if (!grid.rowMode || grid.columns!==1 || grid.currentIndex!==1
                || !captionFits(grid.currentItem,true) || grid.currentItem.height>grid.height) return 17;
            if (grid.parent.border.width<=0) return 18;
            width=920; height=600;
            Appearance.uiFontScale=1;
            Appearance.densityScale=1;
            Appearance.cornerRadiusScale=1;
            Appearance.globalBorderEnabled=false;
            break;
        case 7:
            if (grid.rowMode || grid.columns<2 || grid.parent.border.width!==0
                || !captionFits(grid.currentItem,false)) return 19;
            dismiss();
            dismiss();
            if (cancellations!==1 || grid.model!==null || folderModel) return 15;
            return 0;
        }
        return -1;
    }
    Timer {
        interval: 40; running: true; repeat: true
        onTriggered: {
            const result=root.check();
            if (result>=0) Qt.exit(result);
        }
    }
    Timer { interval: 6000; running: true; onTriggered: Qt.exit(99) }
}
""", encoding="utf-8")
    return imports, probe


def make_touch_probe(home: Path) -> tuple[Path, Path]:
    imports = _picker_imports(home)
    probe = home / "Probe.qml"
    probe.write_text("""import QtQuick
import QtTest
import qs.ui
import qs.commons

Window {
    id: root
    width: 500; height: 300; visible: true
    property int stage: 0
    property int clears: 0
    property int colors: 0
    property int picks: 0
    WallpaperActions {
        id: overlay
        anchors.centerIn: parent
        width: 240; height: 140
        onChooseFile: ++root.picks
        onClearWallpaper: ++root.clears
        onChooseColor: ++root.colors
    }
    TestEvent { id: touch }
    function tap(index) {
        const seq=touch.touchEvent(overlay);
        const x=overlay.width/2+index*overlay.slotWidth, y=overlay.height/2;
        seq.press(0,overlay,x,y);
        seq.commit();
        seq.release(0,overlay,x,y);
        seq.commit();
    }
    function step() {
        switch(stage++) {
        case 0:
            Appearance.reducedMotion=true;
            if (overlay.revealed) return 1;
            tap(1);
            break;
        case 1:
            if (!overlay.revealed || clears!==0) return 2;
            tap(1);
            break;
        case 2:
            if (clears!==1) return 3;
            overlay.paletteEnabled=false;
            tap(0);
            break;
        case 3:
            if (colors!==0 || !overlay.revealed) return 4;
            tap(-1);
            break;
        case 4:
            if (picks!==1) return 5;
            overlay.actionsEnabled=false;
            tap(1);
            break;
        case 5:
            if (clears!==1 || overlay.revealed) return 6;
            return 0;
        }
        return -1;
    }
    Timer {
        interval: 70; running: true; repeat: true
        onTriggered: {
            const result=root.step();
            if (result>=0) Qt.exit(result);
        }
    }
    Timer { interval: 6000; running: true; onTriggered: Qt.exit(99) }
}
""", encoding="utf-8")
    return imports, probe


def make_directory_probe(home: Path) -> tuple[Path, Path]:
    imports = _picker_imports(home, virtual_files=False)
    files = home / "samples"
    (files / "album").mkdir(parents=True)
    for name in ("album/nested.txt", "a#100%.txt", "ignored.csv"):
        (files / name).write_text("sample", encoding="utf-8")
    siblings = ["count", "count#2", "count%232", "count%25232", "percent%100",
                "percent%25100", "with #100%", "中文", "count%2F2"]
    if os.name != "nt":
        siblings += ["count?2", "count%3F2", "count "]
    for i, name in enumerate(siblings):
        folder = home / "cases" / name
        folder.mkdir(parents=True)
        (folder / f"item-{i}.txt").write_text("sample", encoding="utf-8")
    probe = home / "Probe.qml"
    probe.write_text("""import QtQuick
import qs.commons
import qs.services

FilePickerWindow {
    id: root
    width: 920; height: 600
    property int stage: 0
    property string sample: normalizePath(Qt.resolvedUrl("samples").toString())
    property string base: normalizePath(Qt.resolvedUrl("cases").toString())
    property var siblings: ["count", "count#2", "count%232", "count%25232", "percent%100",
        "percent%25100", "with #100%", "中文", "count%2F2"].concat(
        Qt.platform.os==="windows" ? [] : ["count?2", "count%3F2", "count "])
    property int sibling: 0
    property var acceptances: []
    nameFilters: ["*.txt"]
    onAccepted: (path,directory) => acceptances.push([path,directory])
    function check() {
        const grid=fileGridView;
        switch(stage) {
        case 0:
            if (folderModel || grid.model) return 1;
            Appearance.reducedMotion=true;
            openAt(sample);
            break;
        case 1:
            if (folderLoading || grid.count!==2 || !grid.currentItem) return -1;
            grid.choose(0);
            if (!selectedIsDir || selectedName!=="album" || selectedPath!==sample+"/album" || selectionValid) return 2;
            handleReturn();
            break;
        case 2:
            if (folderLoading || grid.count!==1 || !grid.currentItem) return -1;
            grid.choose(0);
            if (!selectionValid || selectedIsDir || selectedPath!==sample+"/album/nested.txt") return 3;
            handleReturn();
            if (folderModel || acceptances.length!==1 || acceptances[0][1]
                || acceptances[0][0]!==sample+"/album/nested.txt") return 4;
            openAt(sample);
            break;
        case 3:
            if (folderLoading || grid.count!==2 || !grid.currentItem) return -1;
            grid.choose(1);
            if (!selectionValid || selectedPath!==sample+"/a#100%.txt") return 5;
            setHiddenFilesVisible(true);
            if (folderModel || grid.model || hasSelection) return 6;
            break;
        case 4:
            if (!showHiddenFiles || folderLoading || grid.count!==2 || !grid.currentItem) return -1;
            if (!folderModel.showHidden || hasSelection) return 7;
            selectionMode=FilePickerWindow.Folders;
            break;
        case 5:
            if (folderLoading || grid.count!==1 || !grid.currentItem) return -1;
            grid.choose(0);
            if (!selectionValid || selectedPath!==sample+"/album") return 8;
            handleReturn();
            if (folderModel || acceptances.length!==2 || !acceptances[1][1]
                || acceptances[1][0]!==sample+"/album") return 9;
            selectionMode=FilePickerWindow.Files;
            openAt(base+"/"+siblings[0]);
            break;
        case 6:
            if (folderLoading) return -1;
            if (!folderReady) return 10;
            if (grid.count!==1 || !grid.currentItem) return -1;
            grid.choose(0);
            const path=base+"/"+siblings[sibling]+"/item-"+sibling+".txt";
            if (selectedPath!==path || !selectionValid || normalizePath(encodeFileUrl(path))!==path) return 11;
            if (++sibling<siblings.length) {
                navigateTo(base+"/"+siblings[sibling]);
                return -1;
            }
            selectionMode=FilePickerWindow.Folders;
            allowCurrentFolderSelection=true;
            navigateTo(base+"/count#missing");
            break;
        case 7:
            if (folderReady || folderLoading || grid.model || currentFolderIsSelection || selectionValid) return 12;
            handleReturn();
            if (!visible || acceptances.length!==2) return 13;
            navigateUp();
            break;
        case 8:
            if (folderLoading || grid.count!==siblings.length) return -1;
            if (!currentFolderIsSelection || currentPath!==base) return 14;
            handleReturn();
            if (folderModel || acceptances.length!==3 || !acceptances[2][1] || acceptances[2][0]!==base) return 15;
            return 0;
        }
        ++stage;
        return -1;
    }
    Timer {
        interval: 60; running: true; repeat: true
        onTriggered: {
            const result=root.check();
            if (result>=0) Qt.exit(result);
        }
    }
    Timer { interval: 20000; running: true; onTriggered: Qt.exit(90+root.stage) }
}
""", encoding="utf-8")
    return imports, probe


@unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
class FilePickerBehaviorTest(unittest.TestCase):
    def test_keyboard_selection_layout_and_focus(self):
        self._run_probe(make_picker_probe)

    @unittest.skipUnless((QML_RUNNER.parents[1] / "qml/QtTest/qmldir").is_file(), "Qt Test unavailable")
    def test_touch_requires_reveal_before_clear_and_ignores_disabled_actions(self):
        self._run_probe(make_touch_probe)

    @unittest.skipUnless((QML_RUNNER.parents[1] / "qml/Qt/labs/folderlistmodel/qmldir").is_file(),
                         "Qt Labs folder model unavailable")
    def test_real_directory_lifecycle_navigation_and_filtering(self):
        self._run_probe(make_directory_probe)

    def _run_probe(self, make_probe):
        with TempEnv() as env:
            imports, probe = make_probe(env.home)
            command = [str(QML_RUNNER), "-I", str(imports), str(probe)]
            result = subprocess.run(
                command, cwd=env.home, capture_output=True, text=True, encoding="utf-8", timeout=25,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                     "QT_QUICK_CONTROLS_STYLE": "Basic", "QML_DISABLE_DISK_CACHE": "1"},
            )
            self.assertEqual(result.args, command)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for warning in ("TypeError", "ReferenceError", "Binding loop", "Cannot assign", "Unable to assign",
                        "Cannot set activeFocusOnTab"):
            self.assertNotIn(warning, output)
