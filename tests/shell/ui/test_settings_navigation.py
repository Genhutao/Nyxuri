"""Settings navigation, deep-link serials, catalogue refresh and lazy page ownership."""

from __future__ import annotations

import os
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.shell.sidebars.test_sidebars_m3 import QML_RUNNER, SHELL, _fn_source, _setup_mock_qs_tree
from tests.utils import TempEnv


SETTINGS = SHELL / "plugins" / "settings"
SERVICES = SHELL / "services"
QML_TEST_RUNNER = QML_RUNNER.with_name("qmltestrunner")


@unittest.skipUnless(shutil.which("node"), "node is needed for settings JS contracts")
class SettingsNavigationTest(unittest.TestCase):
    def execute(self, script: str) -> None:
        with TempEnv() as env:
            result = subprocess.run(
                ["node", "-"], input="const assert = require('node:assert/strict');\n" + script,
                cwd=env.home, encoding="utf-8", text=True, capture_output=True, timeout=30,
            )
        self.assertEqual(result.args, ["node", "-"])
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_theme_deep_links_open_only_the_owning_tab(self):
        self.execute(_fn_source(SETTINGS / "ThemePage.qml", "tabForAnchor") + """
assert.equal(tabForAnchor("theme"), "styles");
assert.equal(tabForAnchor("theme.section.styles"), "styles");
assert.equal(tabForAnchor("theme.section.style-export"), "styles");
assert.equal(tabForAnchor("theme.section.readability"), "surfaces");
assert.equal(tabForAnchor("theme.section.m3-expressive"), "surfaces");
assert.equal(tabForAnchor("theme.section.matugen-extract"), "colors");
assert.equal(tabForAnchor("theme.section.matugen-color-scheme"), "colors");
assert.equal(tabForAnchor("theme.section.fonts"), "desktop");
assert.equal(tabForAnchor("theme.section.matugen-template-generation"), "templates");
""")

    def test_initial_catalogue_and_hot_reload_use_the_new_titles(self):
        self.execute(_fn_source(SERVICES / "SpotlightCatalog.qml", "rebuild") + """
let locale = "en";
const I18n = {tr(title, context) {return locale + "/" + context + "/" + title;}};
const root = {_index: {}, title() {throw Error("read from a stale lookup table");}};
const PluginRegistry = {
    actions: [],
    settingsRoutes: [{id: "audio", title: "Audio", context: "Root", description: "Devices"},
                     {id: "audio.input", title: "Input", context: "Page"}],
    settingsAnchors: [{id: "gain", title: "Gain", context: "Entry", route: "audio.input"}]
};
rebuild();
assert.equal(root.settings[0].description, "en/Root/Devices");
assert.equal(root.settings[0].sourceDescription, "Devices");
assert.equal(root.settings[2].title, "en/Entry/Gain");
assert.equal(root.settings[2].breadcrumb, "en/Root/Audio → en/Page/Input");
assert.equal(root.routes[0].title, "Audio");
locale = "zh";
PluginRegistry.settingsRoutes[1].title = "Microphone";
rebuild();
assert.equal(root.settings[2].breadcrumb, "zh/Root/Audio → zh/Page/Microphone");
assert.equal(root.settings[2].sourceTitle, "Gain");
PluginRegistry.settingsRoutes.pop();
rebuild();
assert.deepEqual(root.settings.map(x => x.id), ["audio"]);
assert.equal(root._index.gain, undefined);
""")

    def test_search_reuses_normalized_fields_and_matches_across_languages(self):
        self.execute((SETTINGS / "SettingsSearchIndex.js").read_text(encoding="utf-8") + """
const input = {id: "devices.audio_input", title: "麦克风", sourceTitle: "Microphone",
               description: "输入增益", sourceDescription: "Input volume", breadcrumb: "声音 → 输入",
               aliases: ["Mic", "Record device"], anchor: true};
const page = {id: "audio", title: "声音", sourceTitle: "Sound", description: "microphone"};
const entries = indexSettings([null, page, input]);
assert.deepEqual(search(entries, " 麦克风 "), [input]);
assert.equal(search(entries, "ＭＩＣＲＯＰＨＯＮＥ")[0], input);
for (const query of ["devices.audio_input", "micro  输入", "输入 record", "mic volume", "volume mic"])
    assert.deepEqual(search(entries, query), [input]);
assert.deepEqual(search(entries, "mic speaker"), []);
assert.deepEqual(search(entries, "  "), []);
assert.deepEqual(search(entries, "声音"), [page, input]);
assert.equal(search(indexSettings(Array(100).fill(input)), "mic").length, 30);
""")

    def test_search_serial_does_not_consume_the_next_request(self):
        source = SERVICES / "SettingsSearch.qml"
        self.execute("\n".join(_fn_source(source, name) for name in ("retrySearch", "trySearch")) + """
const queued = [];
const root = globalThis;
const Qt = {callLater: f => queued.push(f)};
root.trySearch = trySearch;
root.searchTarget = {id: "one"};
root.searchWindow = {visible: true, advanceSearchTarget() {return "loading";}};
root.searchSerial = 1;
root._retryQueued = false;
root.applyingSearch = false;
retrySearch();
root.searchSerial = 2;
root._retryQueued = false;
root.searchTarget = {id: "two"};
retrySearch();
queued.shift()();
retrySearch();
assert.equal(queued.length, 1);
queued.shift()();
assert.equal(root._retryQueued, false);
root.searchWindow.advanceSearchTarget = () => {throw Error("test");};
assert.throws(trySearch, /test/);
assert.equal(root.applyingSearch, false);
const I18n = {tr: text => text};
root.cancelSearch = () => {root.searchTarget = null;};
root.reportSearchError = text => {root.error = text;};
root.searchWindow.advanceSearchTarget = () => "unavailable";
trySearch();
assert.equal(root.searchTarget, null);
assert.equal(root.error, "This setting is currently unavailable");
""")

    def test_tray_anchor_opens_the_selected_bars_instance_without_editing_it(self):
        page = SHELL / "plugins" / "bar" / "GeneralBarPage.qml"
        funcs = ("trayEditorUid", "openWidgetEditor", "openSearchPath", "handleBack", "showOverview")
        self.execute("\n".join(_fn_source(page, name) for name in funcs) + """
let searchRequestSerial = -1;
const root = {trayEditorUid, openWidgetEditor, showOverview, currentSection: "overview"};
const Loader = {Ready: 1, Loading: 2, Error: 3};
const widgetEditorLoader = {status: Loader.Loading};
const SettingsSearch = {searchTarget: {id: "bar.modules.tray"}};
const disabled = {widgetId: "tray", uid: "hidden", enabled: false};
const nested = {widgetId: "tray", uid: "inside"};
const group = {widgetId: "capsuleGroup", members: [{widgetId: "clock"}, nested]};
const lanes = {left: [disabled], middle: [], right: [group]};
const original = JSON.stringify(lanes);
const PersonalizationConfig = {laneEntries: zone => lanes[zone], capsuleMembers: e => e.members};
assert.equal(openSearchPath([], 1), "loading");
assert.equal(root.widgetEditorUid, "inside");
assert.equal(root.currentSection, "widget");
assert.equal(root.barTab, "modules");
widgetEditorLoader.status = Loader.Ready;
widgetEditorLoader.item = {widgetId: "tray"};
assert.equal(openSearchPath([], 1), "ready");
assert.equal(JSON.stringify(lanes), original);
assert.equal(handleBack(), true);
assert.equal(root.currentSection, "overview");
lanes.right = [];
assert.equal(openSearchPath([], 2), "ready");
assert.equal(root.widgetEditorUid, "hidden");
lanes.left = [];
assert.equal(openSearchPath([], 3), "unavailable");
assert.equal(root.currentSection, "overview");
SettingsSearch.searchTarget.id = "bar.modules.components";
assert.equal(openSearchPath([], 4), "ready");
assert.equal(root.currentSection, "overview");
""")

    def test_history_is_bounded_and_uses_ids_after_reordering(self):
        window = SETTINGS / "ControlCenterWindow.qml"
        self.execute("\n".join(_fn_source(window, name) for name in ("rememberPage", "navigateHistory")) + """
const root = {_history: [], _historyIndex: -1, detailActive: true,
              goBack: () => false, pages: [], currentPage: 0,
              selectPage(i) {this.currentPage = i; rememberPage(this.pages[i].id); return true;}};
for (let i = 0; i < 200; i++) rememberPage(String(i));
assert.equal(root._history.length, 32);
root.pages = [{id:"199"}, {id:"197"}, {id:"extra"}];
assert.equal(navigateHistory(-1), true);
assert.equal(root.currentPage, 1);
assert.equal(navigateHistory(1), true);
assert.equal(root.currentPage, 0);
navigateHistory(-1);
root.selectPage(2);
assert.equal(navigateHistory(1), false);
const before = root._history.length;
rememberPage("extra");
assert.equal(root._history.length, before);
root.goBack = () => true;
assert.equal(navigateHistory(-1), true);
assert.equal(root.currentPage, 2);
""")


def make_settings_probe(home: Path) -> tuple[Path, Path]:
    """Exercise the actual window and service under Qt's offscreen platform."""
    imports = _setup_mock_qs_tree(home)
    ui, services = imports / "qs/ui", imports / "qs/services"
    prefs = ui / "preferences"
    prefs.mkdir()
    qs = imports / "Quickshell"
    wayland = qs / "Wayland"
    wayland.mkdir(parents=True)
    for folder, module in ((qs, "Quickshell"), (wayland, "Quickshell.Wayland"),
                           (prefs, "qs.ui.preferences")):
        (folder / "qmldir").write_text("module " + module + "\n", encoding="utf-8")

    def register(folder: Path, name: str, body: str, *, singleton: bool = False) -> None:
        prefix = "singleton " if singleton else ""
        with (folder / "qmldir").open("a", encoding="utf-8") as module:
            module.write(f"{prefix}{name} 1.0 {name}.qml\n")
        (folder / f"{name}.qml").write_text(body, encoding="utf-8")

    register(qs, "Singleton", "import QtQuick\nItem {}")
    register(qs, "FloatingWindow", """import QtQuick
Window {
    property int implicitWidth: 0
    property int implicitHeight: 0
    width: implicitWidth
    height: implicitHeight
}""")
    register(wayland, "CompositorBlurRegion",
             "import QtQuick\nItem { property var targetWindow; property var backgroundItem }")
    register(ui, "StyledText", "import QtQuick\nText {}")
    shutil.copytree(SHELL / "ui" / "shapes", ui / "shapes")
    for name in ("StyledListView", "WheelScrollController", "MaterialShapeCanvas", "SplitMenuButton"):
        register(ui, name, (SHELL / "ui" / f"{name}.qml").read_text(encoding="utf-8"))
    register(ui, "StyledScrollBar", "import QtQuick.Controls\nScrollBar {}")
    register(ui, "InlineStatusBanner", "import QtQuick\nItem { property string message; property string tone }")
    register(prefs, "ConnectedRect", (SHELL / "ui/preferences/ConnectedRect.qml").read_text(encoding="utf-8"))
    register(ui, "SettingsSearchAnchor", """import QtQuick
Item {
    property bool registerAnchor
    property string anchorId
    property Item target
    property bool wholePage
    property int revealed: -1
    function polishTarget() {}
    function reveal(serial) { revealed = serial; return true; }
}""")
    mocks = {
        "BlurService": "function backgroundColor(c) {return c;}",
        "StateProjection": "function isEnabledUnit(id) {return true;}",
        "PluginRegistry": """property var failedPlugins: []
signal pluginsChanged()
function dependenciesReady(id) {return true;}""",
        "ShellStartupService": "function trippedUnitList() {return [];}",
        "ConfigService": """property bool degraded: false
property bool writeFailed: false
property string lastError: ""
property string writeError: ""
property var diagnostics: []""",
        "NotificationService": "property bool historyDegraded: false; property bool historySaveFailed: false",
        "SpotlightCatalog": """property int creations: 0
property var routes: ["general", "audio", "about"].map(id => ({
    id, title: id, pluginId: "shell." + id, group: "system", icon: "settings", path: [id]
}))
property var settings: routes
function title(id) {return id;}
function description(id) {return id;}
function route(id) {return null;}
function setting(id) {return null;}""",
    }
    for name, body in mocks.items():
        register(services, name, "pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}", singleton=True)
    register(services, "SettingsSearch", (SERVICES / "SettingsSearch.qml").read_text(encoding="utf-8"), singleton=True)
    shutil.copyfile(SERVICES / "SettingsSearchPolicy.js", services / "SettingsSearchPolicy.js")
    (home / "components").mkdir()
    for source in ("ControlCenterWindow.qml", "SettingsPageHost.qml", "NexusNavPane.qml", "NexusNavRow.qml",
                   "SettingsSearchIndex.js", "components/NexusSearchBar.qml", "components/VerticalFadeFlickable.qml"):
        shutil.copyfile(SETTINGS / source, home / source)
    (home / "SchemaSettingsPage.qml").write_text("""import QtQuick
import qs.services
Item {
    property string settingsRoute: ""
    property string section: ""
    property bool presentationActive: false
    function openSection(value) {section = value;}
    Component.onCompleted: SpotlightCatalog.creations++
}
""", encoding="utf-8")
    probe = home / "probe.qml"
    probe.write_text("""import QtQuick
import qs.services
ControlCenterWindow {
    id: window
    width: 760
    height: 500
    property int step: 0
    SettingsPageHost {
        id: extra
        visible: false
    }
    Component.onCompleted: {
        SettingsSearch.searchWindow = window;
        window.showWindow();
    }

    Timer {
        running: true
        repeat: true
        interval: 30
        onTriggered: {
            const page = window.currentPageItem;
            switch (window.step) {
            case 0:
                if (page || SpotlightCatalog.creations || window.compactShowDetail) return Qt.exit(1);
                window.openPageSection("audio", "first");
                break;
            case 1:
                if (!page) return;
                if (page.settingsRoute !== "audio" || page.section !== "first" || !page.presentationActive) return Qt.exit(2);
                window.openPageSection("about", "second");
                if (page.section !== "first" || page.presentationActive || page.enabled) return Qt.exit(3);
                break;
            case 2:
                if (!page) return;
                if (page.settingsRoute !== "about" || page.section !== "second") return Qt.exit(4);
                if (!window.goBack() || window.compactShowDetail || page.presentationActive) return Qt.exit(5);
                if (!window.navigateHistory(-1)) return Qt.exit(6);
                break;
            case 3:
                if (!page) return;
                if (page.settingsRoute !== "audio") return Qt.exit(7);
                window.width = 1024;
                window.handleSearchActivation({id: "about", path: ["about"], anchor: true});
                if (!SettingsSearch.searchTarget) return Qt.exit(8);
                // Supply a test anchor after the page is ready.
                break;
            case 4:
                if (!page) return;
                if (page.settingsRoute !== "about") return Qt.exit(9);
                SettingsSearch.searchAnchors = {about: window.searchPageAnchor};
                SettingsSearch.retrySearch();
                break;
            case 5:
                if (SettingsSearch.searchTarget) return;
                if (window.searchPageAnchor.revealed !== SettingsSearch.searchSerial) return Qt.exit(10);
                SpotlightCatalog.routes = SpotlightCatalog.routes.slice(1);
                if (window.currentRouteId !== "about" || window.currentPage !== 1) return Qt.exit(11);
                window.openPage("audio");
                window.openPage("about");
                break;
            case 6:
                if (!page) return;
                if (page.settingsRoute !== "about" || SpotlightCatalog.creations !== 4) return Qt.exit(12);
                extra.source = Qt.resolvedUrl("missing-fixture.qml");
                break;
            case 7:
                if (!extra.failed) return;
                extra.retry();
                break;
            case 8:
                if (!extra.failed) return;
                extra.owner = "shell.recovery";
                extra.route = "recovery";
                extra.source = Qt.resolvedUrl("SchemaSettingsPage.qml");
                break;
            case 9:
                if (!extra.ready) return;
                if (extra.failed || extra.item.settingsRoute !== "recovery"
                        || extra.currentLayer.searchAnchorOwner !== "shell.recovery") return Qt.exit(13);
                extra.source = "";
                break;
            case 10:
                if (extra.currentLayer || extra.pendingLayer) return;
                if (extra.item || extra.ready || extra.failed) return Qt.exit(14);
                return Qt.exit(0);
            }
            window.step++;
        }
    }
    Timer {
        running: true
        interval: 8000
        onTriggered: Qt.exit(100 + window.step)
    }
}
""", encoding="utf-8")
    return imports, probe


class SettingsNavigationQmlTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
    def test_window_lifetime_and_same_url_schema_routes(self):
        self.run_probe(QML_RUNNER)

    @unittest.skipUnless(QML_TEST_RUNNER.is_file(), "Qt 6 Quick Test unavailable")
    def test_keyboard_navigation_and_visible_software_rows(self):
        self.run_probe(QML_TEST_RUNNER)

    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
    def test_two_live_faces_cover_the_viewport_during_handoff(self):
        self.run_probe(QML_RUNNER, animated=True)

    def run_probe(self, runner, *, animated=False):
        with TempEnv() as env:
            imports, probe = make_settings_probe(env.home)
            if animated:
                appearance = imports / "qs/commons/Appearance.qml"
                appearance.write_text(appearance.read_text(encoding="utf-8").replace(
                    "bool animationsEnabled: false", "bool animationsEnabled: true"), encoding="utf-8")
                probe.write_text(PAGE_HANDOFF, encoding="utf-8")
            if runner == QML_TEST_RUNNER:
                fixture = Path(__file__).with_name("tst_settings_navigation.qml")
                shutil.copyfile(fixture, env.home / fixture.name)
                command = [str(runner), "-input", str(env.home / fixture.name)]
            else:
                command = [str(runner), str(probe)]
            result = subprocess.run(
                command, cwd=env.home,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QML_IMPORT_PATH": str(imports),
                     "QML2_IMPORT_PATH": str(imports), "QT_QUICK_BACKEND": "software"},
                text=True, capture_output=True, timeout=30,
            )
            self.assertEqual(result.args, command)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for diagnostic in ("ReferenceError", "Binding loop detected", "TypeError", "Cannot assign"):
            self.assertNotIn(diagnostic, output)


PAGE_HANDOFF = """
import QtQuick
Window {
    id: win
    width: 641
    height: 473
    visible: true
    SettingsPageHost {
        id: host
        anchors.fill: parent
        asynchronous: false
        presentationActive: true
        vertical: true
        route: "first"
        source: Qt.resolvedUrl("SchemaSettingsPage.qml")
    }
    Timer { running: true; interval: 7000; onTriggered: Qt.exit(90) }
    Timer {
        running: true
        repeat: true
        interval: 20
        property int step: 0
        property int samples: 0
        property bool raisedOld: false
        onTriggered: {
            switch (step) {
            case 0:
                if (!host.ready) return;
                host.holdPresentation = true;
                host.navigationDepth = 1;
                host.route = "second";
                break;
            case 1:
                if (!host.pendingLayer?.loadedReady) return;
                if (host.ready || !host.currentLayer.visible || host.currentLayer.enabled
                        || host.currentLayer.portion !== 1 || host.turnProgress !== 0) return Qt.exit(51);
                host.holdPresentation = false;
                if (host.turnProgress || host.item.settingsRoute !== "first") return Qt.exit(52);
                break;
            case 2:
                if (!host.ready) {
                    if (host.turnProgress > 0 && host.currentLayer.portion === 1) raisedOld = true;
                    return;
                }
                if (host.retiringLayer) {
                    const a = host.retiringLayer, b = host.currentLayer;
                    if (a.enabled || !b.enabled || a.fromEnd === b.fromEnd || a.vertical !== b.vertical
                            || a.revealed + b.revealed !== a.span || a.page.width !== win.width
                            || b.page.height !== win.height) return Qt.exit(53);
                    ++samples;
                    return;
                }
                if (host.turnProgress) return;
                if (!raisedOld || !samples || host.item.settingsRoute !== "second"
                        || host.currentLayer.portion !== 1) return Qt.exit(54);
                host.vertical = false;
                host.navigationDepth = 0;
                host.route = "first";
                samples = 0;
                break;
            case 3:
                if (host.turnProgress >= 0 && !host.ready) return;
                if (host.retiringLayer) {
                    if (host.currentLayer.fromEnd || host.currentLayer.vertical
                            || host.currentLayer.revealed + host.retiringLayer.revealed !== win.width)
                        return Qt.exit(55);
                    ++samples;
                }
                if (!host.ready || host.turnProgress) return;
                if (!samples || host.retiringLayer || host.item.settingsRoute !== "first") return Qt.exit(56);
                return Qt.exit(0);
            }
            ++step;
        }
    }
}
"""
