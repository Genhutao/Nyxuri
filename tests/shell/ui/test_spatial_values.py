"""Exercise portable spatial preferences through the actual config helpers."""
import json
import os
import subprocess
import tomllib
import unittest

from tests.shell._config_js import _module, run_config_js
from tests.shell.sidebars.test_sidebars_m3 import QML_RUNNER, _fn_source
from tests.shell.ui.test_spatial_preview import make_preview_probe
from tests.utils import SHELL_DIR, TempEnv


DEFAULTS = {
    "shellDetailMotion": "subtle", "shellTravelScale": 1, "shellPressScale": 1,
    "shellStaggerScale": 1, "shellFocusWidth": 2, "shellStateLayerScale": 1,
    "shellShakeScale": 1, "shellDefocusScale": 1,
    "shellSpatialDepth": 1, "shellPointerTilt": 1, "shellSpatialView": "perspective",
}


def transfer_probe(home):
    imports, probe = make_preview_probe(home)
    probe.write_text(r'''import QtQuick
import qs.plugins.settings
import qs.services
Item {
    id: root
    SpatialBackend { id: settings }
    function check() {
        const read = v => settings.parse('{"shellTravelScale":' + v + '}');
        // Qt's JSON.parse may accept these decimal forms even when Node rejects them.
        for (const v of [".5", "1.", "1.e-3", "-.0", "1e-324", "1e400"])
            if (read(v) !== null) return 1;
        if (read("0.5").shellTravelScale !== .5 || read("1e-3").shellTravelScale !== .001 ||
                read("0e-324").shellTravelScale !== 0) return 2;
        const future = '{"format":"nyxuri.spatial","version":1,"minor":1,"effects":' +
            '{"shellPressScale":0,"shellSpatialHint":"1e-324 .5 1. 1.e-3"}}';
        if (settings.parse(future).shellPressScale !== 0) return 3;

        const p = PersonalizationConfig;
        settings.change("shellPressScale", .75, false);
        if (settings.apply(read(".5")) || settings.change("shellFocusWidth", 0)) return 4;
        if (settings.apply(settings.parse(settings.serialize()))) return 10;
        if (p.saves || !settings.preview || settings.past.length) return 5;
        ConfigService.promotePending = true;
        if (settings.preview || p.shellPressScale !== 1 || p.saves) return 6;
        ConfigService.promotePending = false;

        // Ignore a stale release after another writer changed the same field.
        settings.change("shellPressScale", .45, false);
        p.setValue("shellPressScale", 1.2, true);
        if (settings.change("shellPressScale", .45, true) || p.shellPressScale !== 1.2) return 7;
        if (settings.canUndo || settings.preview || p.saves !== 1) return 8;
        // Continued movement starts a fresh edit from the new external value.
        settings.change("shellPressScale", .6, false);
        p.setValue("shellPressScale", 1.4, true);
        settings.change("shellPressScale", .62, false);
        settings.finishPreview();
        settings.step(false);
        if (p.shellPressScale !== 1.4 || !settings.canRedo || p.saves !== 4) return 9;
        return 0;
    }
    Timer { running: true; interval: 1; onTriggered: Qt.exit(root.check()) }
    Timer { running: true; interval: 3000; onTriggered: Qt.exit(99) }
}
''', encoding="utf-8")
    return imports, probe


class SpatialValues(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
    def test_qt_transfer_and_interrupted_drag(self):
        with TempEnv() as env:
            imports, probe = transfer_probe(env.home)
            result = subprocess.run(
                [str(QML_RUNNER), "-I", str(imports), str(probe)], cwd=env.home,
                capture_output=True, text=True, timeout=15,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software"},
            )
            self.assertEqual(result.args, [str(QML_RUNNER), "-I", str(imports), str(probe)])
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def evaluate(self, script: str, *, toml: bool = False):
        # run_config_js isolates HOME with TempEnv and checks the Node invocation.
        return run_config_js(
            self,
            _module("ConfigSchema", "services/config/ConfigSchema.js", "normalizeLeaf, isPlainObject")
            + _module("Spatial", "plugins/settings/SpatialValues.js",
                      "declared, defaults, snapshot, same, serialize, parse, setValue, apply, valid, maxLength")
            + "const schema = Defs.SCHEMA, factory = Spatial.defaults(schema);\n" + script,
            toml=toml,
        )

    def test_old_settings_and_invalid_leaf_fallbacks(self):
        result = self.evaluate("""
            const old = Schema.normalizeTree({effects: {shellReducedMotion: true}}, schema, {}, []);
            const bad = {effects: {
                shellDetailMotion: "other", shellTravelScale: -1, shellPressScale: 8,
                shellStaggerScale: "invalid", shellFocusWidth: 0, shellStateLayerScale: false,
                shellSpatialDepth: 2, shellSpatialView: "3d", shellReducedMotion: true,
                shellShakeScale: -1, shellDefocusScale: 6
            }};
            const issues = [];
            const loaded = Schema.normalizeTree(bad, schema, {}, issues);
            console.log(JSON.stringify({
                factory, old: Spatial.snapshot(old.effects), declared: Spatial.declared(bad, schema),
                loaded: Spatial.snapshot(loaded.effects), reduced: loaded.effects.shellReducedMotion,
                issues: issues.map(item => item.path)
            }));
        """)
        self.assertEqual(result["factory"], DEFAULTS)
        self.assertEqual(result["old"], DEFAULTS)
        self.assertEqual(result["declared"], result["loaded"])
        self.assertEqual(result["loaded"], {
            **DEFAULTS, "shellTravelScale": 0, "shellPressScale": 1.5,
            "shellFocusWidth": 1, "shellSpatialDepth": 1.5, "shellShakeScale": 0, "shellDefocusScale": 1.5,
        })
        self.assertTrue(result["reduced"])
        self.assertCountEqual(result["issues"], [
            "effects.shellDetailMotion", "effects.shellStaggerScale",
            "effects.shellStateLayerScale", "effects.shellSpatialView",
        ])

    def test_personalization_codec_round_trip_and_minimal_delta(self):
        result = self.evaluate(
            _module("Codec", "services/personalization/PersonalizationBarCodec.js", "bind, loadFromObject, toJson")
            + _module("Normalize", "services/PersonalizationNormalize.js", "normalizedBoundedReal, normalizedBoundedInt")
            + """
            const host = {...Normalize};
            // Other domains have their own tests. Only [effects] goes through this host.
            for (const key of [
                "normalizedStringMap", "normalizedFillModeMap", "normalizedOption", "normalizedTransition",
                "normalizedIncluded", "normalizedDurationMs", "normalizedEasingMode", "normalizedBezier",
                "normalizedMatugenTemplates", "normalizedCursorTheme", "normalizedHorizontalClockAxes",
                "normalizedHorizontalClockDigits", "normalizedTrayPinnedItems", "normalizedBlockedMediaPlayers",
                "normalizeBarConfigs", "normalizedHotCornerActions", "cloneMap", "barSectionJson"
            ]) host[key] = value => value;
            const fonts = {setConfiguredFamilies() {}, setConfiguredRenderOptions() {}};
            Codec.bind(host, null, null, {schemaVersion: 8}, fonts, {}, {restoredPositions() {}});
            const defaults = Schema.buildDefaults(schema, {});
            const user = {effects: {shellDetailMotion: "off", shellTravelScale: 0.42, shellReducedMotion: true}};
            const base = Engine.buildLayeredConfig(defaults, [{label: "declared", data: user}], {}).userBase;
            const chosen = {
                shellDetailMotion: "expressive", shellTravelScale: 1.5, shellPressScale: 0, shellStaggerScale: 0.4,
                shellFocusWidth: 4, shellStateLayerScale: 0.5, shellSpatialDepth: 0, shellPointerTilt: 0.35, shellSpatialView: "flat",
                shellShakeScale: 0.24, shellDefocusScale: 0
            };
            Codec.loadFromObject(Engine.deepMerge(base, {effects: {...chosen, shellFontScale: 1.25}}));
            const diff = Engine.diffAgainstBase({effects: Codec.toJson().effects}, {effects: base.effects});
            const text = Toml.stringify(diff);
            const loaded = Schema.normalizeTree(Engine.deepMerge(base, Toml.parse(text)), schema, {}, []);
            Codec.loadFromObject(loaded);
            const roundTrip = Spatial.snapshot(host);
            Object.assign(host, Spatial.declared(base, schema));
            const remaining = Engine.diffAgainstBase(Codec.toJson().effects, base.effects);
            Codec.loadFromObject(user);
            console.log(JSON.stringify({
                text, chosen, roundTrip, remaining, reduced: host.shellReducedMotion, old: Spatial.snapshot(host)
            }));
            """,
            toml=True,
        )
        self.assertEqual(result["roundTrip"], result["chosen"])
        self.assertEqual(tomllib.loads(result["text"]), {"effects": {**result["chosen"], "shellFontScale": 1.25}})
        self.assertEqual(result["remaining"], {"shellFontScale": 1.25})
        self.assertEqual(result["old"], {**DEFAULTS, "shellDetailMotion": "off", "shellTravelScale": 0.42})
        self.assertTrue(result["reduced"])

    def test_versioned_export_partial_import_and_limited_forward_compatibility(self):
        result = self.evaluate("""
            const input = {...factory, shellSpatialView: "flat", shellPressScale: 0, shellShakeScale: 0, shellDefocusScale: 1.25,
                shellFocusWidth: 1.7564, shellReducedMotion: true, wallpaperPath: "/private"};
            const base = Spatial.snapshot(input);
            const text = Spatial.serialize(base, schema);
            const future = {format: "nyxuri.spatial", version: 1, minor: 1,
                effects: {shellStaggerScale: 0.25, shellSpatialNewAxis: 4}};
            const read = value => Spatial.parse(JSON.stringify(value), schema, base);
            const older = JSON.parse(Spatial.serialize(factory, schema));
            delete older.effects.shellShakeScale;
            delete older.effects.shellDefocusScale;
            console.log(JSON.stringify({
                text, current: Spatial.parse(text, schema), illegal: Spatial.serialize(input, schema),
                older: read(older),
                partial: read({effects: {shellSpatialDepth: 0.4}}), future: read(future),
                flat: read({shellDetailMotion: "off"}), withoutBase: Spatial.parse('{"shellSpatialDepth":0}', schema),
                base
            }));
        """)
        base = {**DEFAULTS, "shellSpatialView": "flat", "shellPressScale": 0, "shellFocusWidth": 1.7564,
                "shellShakeScale": 0, "shellDefocusScale": 1.25}
        self.assertEqual(json.loads(result["text"]), {"format": "nyxuri.spatial", "version": 1, "effects": base})
        self.assertEqual(result["current"], base)
        self.assertEqual(result["older"], {**DEFAULTS, "shellShakeScale": 0, "shellDefocusScale": 1.25})
        self.assertEqual(result["illegal"], "")
        self.assertEqual(result["partial"], {**base, "shellSpatialDepth": 0.4})
        self.assertEqual(result["future"], {**base, "shellStaggerScale": 0.25})
        self.assertEqual(result["flat"], {**base, "shellDetailMotion": "off"})
        self.assertEqual(result["withoutBase"], {**DEFAULTS, "shellSpatialDepth": 0})
        self.assertEqual(result["base"], base)

    def test_bad_shares_and_unrelated_keys_never_write(self):
        result = self.evaluate("""
            const sharing = JSON.parse(Spatial.serialize(factory, schema));
            const valid = {shellTravelScale: 0.5};
            const inputs = [
                null, 1, [], "text", {}, {effects: {}}, {effects: null},
                {...sharing, version: 2}, {...sharing, version: "1"}, {...sharing, minor: -1},
                {...sharing, format: "foreign"}, {...sharing, plugin: {}},
                {...sharing, minor: 1, effects: {shellSpatialNew: 1}},
                {...sharing, minor: 1, effects: {...valid, shellSpatialNew: {nested: 1}}},
                {...sharing, minor: 1, effects: {...valid, shellReducedMotion: true}},
                {effects: {...valid, shellSpatialNew: true}}, {...valid, constructor: 1},
                {...valid, shellFocusWidth: 0}, {...valid, shellSpatialView: "Flat"},
                {...valid, shellDetailMotion: "hidden"}, {...valid, shellStateLayerScale: 0.49},
                {...valid, shellShakeScale: 1.51}, {...valid, shellDefocusScale: "1"},
                ...[null, "1", true, -0.001, 1.501, [1], {}].map(value => ({...valid, shellPressScale: value}))
            ].map(value => JSON.stringify(value));
            inputs.push(null, "{", "", " ".repeat(Spatial.maxLength) + JSON.stringify(valid),
                '{"shellTravelScale":0.4,"shellTravelScale":1}',
                '{"effects":{"shellPressScale":1,"shellPressScal\\\\u0065":0}}',
                '{"shellTravelScale":0,"__proto__":{"poisoned":1}}', '{"shellTravelScale":1e999}',
                '{"shellTravelScale":1e-324}', '{"shellPressScale":0.01e-322}');
            let writes = 0;
            const config = {ready: true, ...factory, setValue() { ++writes; }, save() { ++writes; }};
            const invalid = [null, [], valid, {...factory, shellTravelScale: NaN}, {...factory, shellFocusWidth: Infinity},
                {...factory, shellReducedMotion: false}, {...factory, shellDetailMotion: ["off"]}];
            console.log(JSON.stringify({
                accepted: inputs.filter(value => Spatial.parse(value, schema) !== null),
                illegal: invalid.some(value => Spatial.apply(value, schema, config)),
                single: Spatial.setValue("shellReducedMotion", false, schema, config, true),
                polluted: ({}).poisoned !== undefined, writes
            }));
        """)
        self.assertEqual(result, {"accepted": [], "illegal": False, "single": False, "polluted": False, "writes": 0})

    def test_ready_preview_commit_noop_and_independent_style(self):
        result = self.evaluate(
            _module("Styles", "plugins/settings/ThemeStyleValues.js", "snapshot, apply")
            + _fn_source(SHELL_DIR / "services/PersonalizationConfig.qml", "setValue")
            + """
            const initial = Schema.buildDefaults(schema, {});
            const calls = [], commits = [];
            const root = {
                ...initial.theme, ...initial.effects, ready: false, shellReducedMotion: true,
                setValue(key, value, persist) { calls.push([key, persist]); setValue(key, value, persist); },
                save() { commits.push(Spatial.snapshot(this)); this._hasUnpersistedPreview = false; }
            };
            const use = value => Spatial.apply(value, schema, root);
            const move = persist => Spatial.setValue("shellPressScale", 0.8, schema, root, persist);
            const next = {...factory, shellPressScale: 0.8, shellSpatialView: "flat"};
            const results = [use(next), move(false)];
            root.ready = true;
            results.push(move(false), move(true), use(next), use(next));
            const edits = calls.slice();
            const style = Styles.snapshot(root);
            style.effects.shellMotionScheme = "standard";
            Styles.apply(style, schema, root, {});
            results.push(Spatial.same(next, Spatial.snapshot(root)), use(factory));
            console.log(JSON.stringify({results, commits, edits, reduced: root.shellReducedMotion,
                scheme: root.shellMotionScheme}));
            """
        )
        self.assertEqual(result["results"], [False, False, True, True, True, False, True, True])
        self.assertEqual(result["edits"], [
            ["shellPressScale", False], ["shellPressScale", True], ["shellSpatialView", False],
        ])
        preview = {**DEFAULTS, "shellPressScale": 0.8}
        chosen = {**preview, "shellSpatialView": "flat"}
        self.assertEqual(result["commits"], [preview, chosen, chosen, DEFAULTS])
        self.assertTrue(result["reduced"])
        self.assertEqual(result["scheme"], "standard")
