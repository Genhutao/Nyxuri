"""Execute Spotlight provider JS and handlers without a QML runtime.

Connection target reevaluation/delivery is modeled explicitly. These tests do
not establish Qt notify delivery, QObject destruction or QML import validity.
"""
import json
import re
import shutil
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

from tests.utils import SHELL_DIR, TempEnv

ROOT = SHELL_DIR
PROVIDER = ROOT / "plugins/launcher/SpotlightSearchProvider.qml"


def function(source, name):
    start = source.index("function " + name + "(")
    opening = source.index("{", start)
    depth, end = 1, opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end]


@unittest.skipUnless(shutil.which("node"), "Node required for provider JS behavior tests")
class TestSpotlightSearchProvider(unittest.TestCase):
    def setUp(self):
        self.env = TempEnv()
        self.env.__enter__()
        self.addCleanup(self.env.__exit__, None, None, None)

    def run_steps(self, steps):
        source = PROVIDER.read_text()
        wallpaper_connection = next(block for block in source.split("    Connections {")[1:]
                                    if "function onWallpapersChanged()" in block)
        target = re.search(r"target:\s*([^\n]+)", wallpaper_connection).group(1)
        # Execute the real local-search algorithms; only unrelated domain data
        # and the Qt binding/signal scheduler are test doubles.
        script = """
const assert = require('node:assert/strict');
const vm = require('node:vm');
"""
        for name, path, dependencies in (
                ("AppOrder", "commons/SpotlightAppOrder.js", ""),
                ("SearchText", "plugins/launcher/SearchText.js", ""),
                ("AppRanking", "plugins/launcher/SpotlightAppRanking.js", "AppOrder, SearchText"),
                ("LocalSearch", "plugins/launcher/SpotlightLocalSearch.js", "AppRanking, SearchText"),
                ("Highlight", "plugins/launcher/views/SearchHighlight.js", "SearchText")):
            js = re.sub(r"^\.(?:pragma|import).*\n", "", (ROOT / path).read_text(encoding="utf-8"), flags=re.M)
            script += f"const {name} = vm.createContext({{{dependencies}}});\n"
            script += f"vm.runInContext({json.dumps(js)}, {name});\n"
        script += """
const ActionGateway = {wallpaperHost: null};
const LauncherState = {externalDragActive: false};
let enabled = true;
const StateProjection = {isEnabled: unit => {assert.equal(unit, 'wallpaper'); return enabled;}};
const ApplicationService = {launcherApplications: []};
const UiPreferences = {spotlightAppOrder: 'name'};
const SpotlightAppUsage = {records: {}};
const SpotlightCatalog = {settings: [], actions: [], available: () => true};
const I18n = {tr: text => ({arg: () => text, toString: () => text})};
const Paths = {previews: 0, fileUrl: path => { Paths.previews++; return 'file://' + path; }};
let closed = 0, rebuilds = 0;
const root = {active: true, query: 'forest', filter: '', results: [],
              capacities: {apps: 6, wallpapers: 4}, retainedResultId: '', error: ''};
const scope = new Proxy(root, {
    has: (obj, key) => key in obj,
    get: (obj, key) => obj[key]
});
function closeRequested() { closed++; }
"""
        # with(scope) emulates unqualified QML property reads/writes in methods.
        for name in ("rebuild", "activate"):
            method = function(source, name)
            opening = method.index("{")
            script += method[:opening + 1] + " with(scope) {" + method[opening + 1:-1] + "}}\n"
        script += "root.rebuild = () => { rebuilds++; rebuild(); };\n"
        for name in ("onWallpaperHostChanged", "onWallpapersChanged", "onBusyChanged",
                     "onExternalDragActiveChanged"):
            script += function(source, name) + "\n"
        script += "function connectionTarget() { return " + target + "; }\n"
        script += """
function host(paths) {
    return {wallpapers: paths, busy: false, calls: [],
            basename: path => path.split('/').pop(), parentFolder: () => '/images',
            setWallpaper(path) { this.calls.push(path); return true; }};
}
function setHost(value) {
    ActionGateway.wallpaperHost = value;
    onWallpaperHostChanged();
}
function emit(sender, handler) {
    // Model Connections target switching; Qt's implementation is not tested.
    if (sender && sender === connectionTarget()) handler();
}
function rows() { return root.results.filter(row => row.provider === 'wallpapers'); }
"""
        script += steps + "\nconsole.log('ok');\n"
        with patch("subprocess.run", wraps=subprocess.run) as runner:
            result = subprocess.run(["node", "-"], input=script, text=True,
                                    capture_output=True, check=True, timeout=10, cwd=self.env.home)
        runner.assert_called_once_with(["node", "-"], input=script, text=True,
                                       capture_output=True, check=True, timeout=10, cwd=self.env.home)
        self.assertEqual(result.stdout.strip(), "ok")

    def test_attach_list_change_replace_and_null_refresh_results(self):
        self.run_steps("""
root.rebuild(); assert.equal(rows().length, 0);
const first = host(['/images/forest-a.png']);
setHost(first); assert.equal(rows()[0].sourceId, first.wallpapers[0]);
first.wallpapers = ['/images/forest-b.png'];
emit(first, onWallpapersChanged);
assert.equal(rows()[0].sourceId, first.wallpapers[0]);
const oldId = rows()[0].id;
const second = host(['/images/forest-c.png']);
setHost(second); assert.equal(rows()[0].sourceId, second.wallpapers[0]);
assert.equal(activate(oldId), false);
const before = rebuilds;
emit(first, onWallpapersChanged); emit(first, onBusyChanged);
assert.equal(rebuilds, before);
const secondId = rows()[0].id;
setHost(null); assert.equal(connectionTarget(), null); assert.equal(rows().length, 0);
assert.equal(activate(secondId), false); assert.equal(closed, 0);
""")

    def test_busy_changes_preserve_refresh_and_activation_guard(self):
        self.run_steps("""
const current = host(['/images/forest.png']); setHost(current);
const id = rows()[0].id;
let before = rebuilds;
current.busy = true; emit(current, onBusyChanged);
assert.equal(rebuilds, before + 1);
assert.equal(activate(id), false); assert.equal(current.calls.length, 0);
before = rebuilds;
current.busy = false; emit(current, onBusyChanged);
assert.equal(rebuilds, before + 1);
assert.equal(activate(id), true); assert.equal(current.calls[0], current.wallpapers[0]);
assert.equal(closed, 1);
""")

    def test_inactive_and_dragging_defer_work_until_existing_refresh(self):
        self.run_steps("""
root.active = false;
const current = host(['/images/forest.png']); setHost(current);
emit(current, onWallpapersChanged); emit(current, onBusyChanged);
assert.equal(root.results.length, 0);
root.active = true; root.rebuild(); assert.equal(rows().length, 1);
LauncherState.externalDragActive = true;
setHost(null); assert.equal(rows().length, 1);
LauncherState.externalDragActive = false; onExternalDragActiveChanged();
assert.equal(rows().length, 0);
setHost(current); root.active = false; setHost(null);
root.active = true; root.rebuild(); assert.equal(rows().length, 0);
""")

    def test_removed_path_and_disabled_wallpaper_do_not_remain_results(self):
        self.run_steps("""
const current = host(['/images/forest.png']); setHost(current);
const id = rows()[0].id;
current.wallpapers = [];
assert.equal(activate(id), false); assert.equal(current.calls.length, 0);
emit(current, onWallpapersChanged); assert.equal(rows().length, 0);
current.wallpapers = ['/images/forest.png']; enabled = false;
assert.equal(activate(id), false); assert.equal(current.calls.length, 0);
emit(current, onWallpapersChanged); assert.equal(rows().length, 0);
""")

    def test_thumbnail_budget_honors_selection_and_stable_ties(self):
        self.run_steps("""
const paths = Array.from({length: 1000}, (_, i) =>
    '/images/' + i + '/' + (i % 2 ? 'Autumn Forest' : 'Forest') + (i % 7) + '.png');
const current = host(paths);
root.capacities.wallpapers = 2;
setHost(current);
assert.equal(Paths.previews, 2);
assert.deepEqual(rows().map(it => it.sourceId).join('|'), [paths[0], paths[14]].join('|'));
root.retainedResultId = 'wallpapers:' + paths[23];
root.rebuild();
assert.equal(Paths.previews, 4);
assert.equal(rows()[1].sourceId, paths[23]);
root.query = 'forest0'; root.rebuild();
assert.equal(rows()[1].sourceId, paths[14]); // old selection no longer matches
for (const query of ['forest', 'autumn', '7', '']) {
    let calls = 0;
    const full = LocalSearch.wallpaperPaths(paths, query, path => {
        calls++; return current.basename(path);
    });
    assert.equal(calls, paths.length);
    for (const limit of [1, 2, 9, 321, 1200])
        assert.deepEqual(LocalSearch.wallpaperPaths(paths, query, current.basename, {limit}), full.slice(0, limit));
}
""")

    def test_app_words_across_fields_keep_literal_relevance_and_usage_order(self):
        self.run_steps("""
const apps = [
    {id: 'web', name: 'Café', genericName: 'Browser', keywords: ['search', 'tools']},
    {id: 'literal', name: 'Search Cafe'},
    {id: 'other', name: 'Cafe', keywords: ['search']},
    {id: 'miss', name: 'Some Other App'}
];
const stats = {};
const opts = {history: {web: {launchCount: 50}}, order: 'most-used', now: 1, stats};
const full = LocalSearch.appResults(apps, 'search cafe', opts);
assert.equal(full.map(it => it.id).join(','), 'literal,web,other');
assert.equal(stats.fieldCacheMisses, apps.length);
const subset = LocalSearch.appResults(apps, 'search cafe', {...opts, limit: 2});
assert.equal(subset.map(it => it.id).join(','), 'literal,web');
assert.equal(stats.fieldCacheHits, apps.length);
assert.equal(LocalSearch.appResults(apps, 'cafe   bRoWser')[0].id, 'web');
assert.equal(LocalSearch.appResults(apps, 'browser nonexistent').length, 0);
assert.equal(LocalSearch.appResults(apps, 'sear ca')[0].id, 'literal');
LocalSearch.clearAppSearchCache();
apps[0].name = 'New Name';
assert.equal(LocalSearch.appResults(apps, 'new name')[0].id, 'web');
""")

    def test_catalog_matches_across_localized_title_alias_and_source(self):
        self.run_steps("""
const catalog = [{id: 'audio', title: '扬声器', sourceTitle: 'Audio', aliases: ['Haut-parléur']}];
for (const query of ['扬声器 audio', 'Haut-parleur', 'audio 扬声器'])
    assert.equal(LocalSearch.matchCatalog(catalog, query)[0].id, 'audio');
assert.equal(LocalSearch.matchCatalog(catalog, 'missing 扬声器').length, 0);
SpotlightCatalog.settings = catalog;
root.filter = 'settings'; root.query = '';
root.rebuild(); assert.equal(root.results[0].sourceId, 'audio');
""")

    def test_highlight_escapes_markup_and_preserves_whole_characters(self):
        self.run_steps("""
const mark = (s, q) => Highlight.highlightContent(s, q, 'red');
assert.equal(mark('Foo <bar>', 'baz'), 'Foo &lt;bar&gt;');
assert.equal(mark('Cafe\\u0301 🎨', 'cafe'), '<font color="red"><b>Cafe\\u0301</b></font> 🎨');
assert.equal(mark('Cafe\\u0301 🎨', '🎨'), 'Cafe\\u0301 <font color="red"><b>🎨</b></font>');
assert.equal(mark('Theme picker', 'pick theme'),
    '<font color="red"><b>Theme</b></font> <font color="red"><b>pick</b></font>er');
assert.equal(mark('A & B', 'a &'), '<font color="red"><b>A &amp;</b></font> B');
""")

    def test_browse_past_first_app_page_then_narrow_and_release(self):
        provider = (ROOT / "plugins/launcher/SpotlightAppProvider.qml").read_text(encoding="utf-8")
        methods = "\n".join(function(provider, name) for name in ("rebuild", "loadMore", "release"))
        self.run_steps("""
function makeAppProvider() {
    const root = {limit:50, loadedLimit:0, hasMore:false, results:[], order:'name'};
    let active = true, query = '';
""" + methods + """
    return Object.assign(root, {rebuild,loadMore,release,search(text) {query=text; rebuild();}});
}
ApplicationService.launcherApplications = Array.from({length:253}, (_, idx) => ({
    id:'org.app.'+idx, name:'Test '+idx
}));
const apps = makeAppProvider();
apps.rebuild(); assert.equal(apps.results.length,50); assert.equal(apps.hasMore,true);
const original = apps.results.map(item=>item.id).join();
LauncherState.externalDragActive = true;
apps.loadMore(); assert.equal(apps.results.length,50);
LauncherState.externalDragActive = false;
apps.loadMore(); assert.equal(apps.results.length,100);
assert.equal(apps.results.slice(0,50).map(item=>item.id).join(),original);
apps.loadMore(); apps.loadMore(); assert.equal(apps.results.length,253);
assert.equal(new Set(apps.results.map(item=>item.id)).size,253);
assert.equal(apps.hasMore,false);
apps.search('test'); assert.equal(apps.results.length,50);
apps.release(); assert.equal(apps.hasMore,false);
assert.equal(apps.results.length,0); assert.equal(apps.loadedLimit,0);
""")
