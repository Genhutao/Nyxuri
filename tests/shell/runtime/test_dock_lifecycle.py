"""Run the Dock's production bindings and callbacks against synthetic state."""

import re
import shutil
import subprocess
import unittest

from tests.shell.runtime.test_launcher_lifecycle import block, function
from tests.utils import SHELL_DIR, TempEnv

DOCK = SHELL_DIR / "plugins/dock"


def binding(text, name):
    return re.search(rf"\b{name}:\s*([^\n]+)", text).group(1)


@unittest.skipUnless(shutil.which("node"), "Node required for Dock JS behavior tests")
class TestDockLifecycle(unittest.TestCase):
    def setUp(self):
        self.env = self.enterContext(TempEnv())
        self.service = (DOCK / "DockService.qml").read_text(encoding="utf-8")

    def run_js(self, source):
        result = subprocess.run(
            ["node", "-"], cwd=self.env.home, capture_output=True, timeout=15,
            text=True, encoding="utf-8", input="const assert = require('node:assert/strict');\n" + source,
        )
        self.assertEqual(result.args, ["node", "-"])
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_only_current_axis_reads_models_even_during_auto_hide(self):
        surface = (DOCK / "DockSurface.qml").read_text(encoding="utf-8")
        apps = (DOCK / "DockApps.qml").read_text(encoding="utf-8")
        instances = re.split(r"\bDockApps\s+(?=\{)", surface)[1:]
        axes = [binding(block(piece, "{"), "enabled") for piece in instances]
        self.assertEqual(len(axes), 2)
        self.run_js("""
const items = [{key: 'app:editor'}], windows = {'app:editor': [{id: 3}]};
let reads = 0;
const DockService = {enabled: true,
    get dockItems() { ++reads; return items; },
    get toplevelsByKey() { ++reads; return windows; }};
function models(dockRoot, visible) {
    return [%s].map(enabled => {
        const root = {enabled, visible};
        root.modelActive = %s;
        return [%s, %s];
    });
}
for (const isVertical of [false, true]) {
    for (const visible of [true, false]) {
        const active = +isVertical;
        reads = 0;
        const rows = models({isVertical}, visible);
        assert.equal(reads, 2);
        assert.equal(rows[active][0], items);
        assert.equal(rows[active][1], windows);
        assert.deepEqual(rows[1 - active], [[], {}]);
        DockService.enabled = false;
        assert.deepEqual(models({isVertical}, visible), [[[], {}], [[], {}]]);
        assert.equal(reads, 2);
        DockService.enabled = true;
    }
}
""" % (", ".join(axes), binding(apps, "modelActive"),
       binding(block(apps, "model: ScriptModel"), "values"), binding(apps, "toplevelsByKey")))

    def test_completion_builds_once_with_or_without_config(self):
        self.run_js("""
const ConfigService = {getSection() { return this.section; }};
const DockModel = {decodeConfig: value => value};
const root = {loaded, loadFromConfigStore, rebuild() { ++this.count; }};
%s
%s
function enabledChanged() %s
function complete() %s
for (const storeReady of [true, false]) {
    for (const section of [null, {options: {position: "top"}, pinned: []}]) {
        Object.assign(ConfigService, {storeReady, section});
        Object.assign(root, {count: 0, ready: false, _options: null, _completed: false});
        enabledChanged();
        assert.equal(root.count, 0);
        complete();
        assert.equal(root.count, 1);
        assert.equal(root.ready, storeReady);
        enabledChanged();
        assert.equal(root.count, 2);
        if (!storeReady) {
            loadFromConfigStore();
            assert.equal(root.count, 3);
        }
        assert.equal(root._options, section && section.options);
    }
}
""" % (function(self.service, "loaded"), function(self.service, "loadFromConfigStore"),
       block(self.service, "onEnabledChanged:"), block(self.service, "Component.onCompleted:")))

    def test_launch_before_history_load_merges_once_and_respects_read_only(self):
        usage = (SHELL_DIR / "services/SpotlightAppUsage.qml").read_text(encoding="utf-8")
        order = (SHELL_DIR / "commons/SpotlightAppOrder.js").read_text(encoding="utf-8")
        self.run_js("""
const AppOrder = (() => { %s; return {addLaunch, mergePending}; })();
%s
const DockModel = {desktopId};
let attempts, writes;
const ApplicationService = {settingsApplication: {id: "settings"}, findById: id => ({id}),
    launchApplication(app) { ++attempts; return app.id !== "failure"; }};
function createUsage() {
    let pending = {}, records = {}, ready = false, writable = false, dirReady = true;
    const usageFile = {setText: text => writes.push(JSON.parse(text).applications)};
    %s
    return {launch, finishLoad, get records() { return records; }};
}
let root, SpotlightAppUsage;
%s
for (const writable of [true, false]) {
    attempts = 0; writes = [];
    SpotlightAppUsage = createUsage();
    root = {enabled: false, _pendingLaunches: {}, count: 0,
        itemFor: () => null, windowsFor: () => [], rebuild() { ++this.count; }};
    assert.equal(launch("app:editor"), false);
    assert.equal(attempts, 0);
    root.enabled = true;
    assert.equal(launch("failure"), false);
    assert.equal(launch("app:editor"), true);
    assert.equal(launch("editor.desktop"), true);
    assert.equal(attempts, 2);
    assert.equal(root.count, 1);
    assert.deepEqual(writes, []);
    SpotlightAppUsage.finishLoad({editor: {launchCount: 4}}, writable);
    SpotlightAppUsage.finishLoad({}, true);
    assert.equal(SpotlightAppUsage.records.editor.launchCount, 5);
    assert.equal(SpotlightAppUsage.records.failure, undefined);
    assert.equal(writes.length, writable ? 1 : 0);
    if (writable) assert.equal(writes[0].editor.launchCount, 5);
}
""" % (order.removeprefix(".pragma library"),
       function((DOCK / "DockModel.js").read_text(encoding="utf-8"), "desktopId"),
       "\n".join(function(usage, k) for k in ("launch", "recordLaunch", "finishLoad", "save")),
       function(self.service, "launch")))
