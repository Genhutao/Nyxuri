"""Check shared styles against real config layers and both TOML parsers."""

import json
import tomllib
import unittest

from tests.shell._config_js import run_config_js
from tests.utils import SHELL_DIR


PRESETS = SHELL_DIR / "commons" / "assets" / "style-presets.json"
SETTINGS = SHELL_DIR / "plugins" / "settings"


class InterfaceStyles(unittest.TestCase):
    def evaluate(self, script: str, *, toml: bool = False):
        return run_config_js(
            self,
            "const presets = " + PRESETS.read_text(encoding="utf-8") + ";\n"
            + (SETTINGS / "ThemeStyleValues.js").read_text(encoding="utf-8")
            + "\nconst schema = Defs.SCHEMA;\n"
            + "const defaults = Schema.buildDefaults(schema, {});\n" + script,
            toml=toml,
        )

    def test_studio_catalog_is_complete_bounded_and_only_contains_style_values(self):
        catalog = json.loads(PRESETS.read_text(encoding="utf-8"))
        self.assertEqual([s["id"] for s in catalog], ["atelier", "bloom", "mist", "grid", "paper", "ink"])
        self.assertEqual(len(set(s["zh"] for s in catalog)), 6)
        self.assertEqual(len(set(s["theme"]["matugenScheme"] for s in catalog)), 6)
        result = self.evaluate("""
            console.log(JSON.stringify({
                valid: validateLibrary(presets, schema, true), keys: effectKeys,
                defaultStyle: same(presets[0], snapshot({...defaults.effects, ...defaults.theme})),
                unique: presets.every((a, i) => presets.findIndex(b => same(a, b)) === i)
            }));
        """)
        self.assertTrue(result["valid"] and result["defaultStyle"] and result["unique"])
        self.assertNotIn("shellReducedMotion", result["keys"])
        self.assertNotIn("shellBlurXray", result["keys"])
        for row in catalog:
            with self.subTest(id=row["id"]):
                self.assertEqual(set(row), {"id", "name", "zh", "theme", "effects"})
                self.assertEqual(set(row["theme"]), {"matugenScheme"})
                self.assertCountEqual(row["effects"], result["keys"])
                self.assertGreaterEqual(row["effects"]["shellBackgroundOpacity"], 0.5)
                for key, value in row["effects"].items():
                    if isinstance(value, float):
                        self.assertEqual(value, round(value, 2), key)

    def test_legacy_defaults_and_existing_font_motion_options_survive_normalization(self):
        result = self.evaluate("""
            const legacy = Schema.normalizeTree({theme: {mode: "dark"}}, schema, {}, []);
            const settings = {
                effects: {
                    shellDensityScale: 1.2, shellFontScale: 4, shellMotionScheme: "standard",
                    shellMotionSpeedScale: 0, shellStrongText: true, shellReducedMotion: true
                },
                theme: { fonts: { uiWeight: "medium", hinting: "full", renderType: "curve" } }
            };
            const state = Schema.normalizeTree(settings, schema, {}, []);
            console.log(JSON.stringify({legacy: legacy.effects, saved: legacy.interfaceStyles.saved,
                mode: legacy.theme.mode, effects: state.effects, fonts: state.theme.fonts}));
        """)
        self.assertEqual(result["mode"], "dark")
        self.assertEqual(result["saved"], [])
        self.assertEqual(result["legacy"]["shellDensityScale"], 1)
        self.assertEqual(result["legacy"]["shellFontScale"], 1)
        self.assertEqual(result["legacy"]["shellMotionScheme"], "expressive")
        self.assertEqual(result["legacy"]["shellMotionSpeedScale"], 1)
        self.assertFalse(result["legacy"]["shellStrongText"])
        self.assertFalse(result["legacy"]["shellReducedMotion"])
        self.assertEqual(result["effects"]["shellDensityScale"], 1.2)
        self.assertEqual(result["effects"]["shellFontScale"], 1.5)
        self.assertEqual(result["effects"]["shellMotionSpeedScale"], 0.5)
        self.assertEqual(result["effects"]["shellMotionScheme"], "standard")
        self.assertTrue(result["effects"]["shellReducedMotion"] and result["effects"]["shellStrongText"])
        self.assertEqual(result["fonts"]["uiWeight"], "medium")
        self.assertEqual(result["fonts"]["hinting"], "full")
        self.assertEqual(result["fonts"]["renderType"], "curve")

    def test_apply_is_an_allowlist_with_one_commit_and_at_most_one_palette_refresh(self):
        result = self.evaluate("""
            const calls = [], saves = [], palettes = [];
            const target = {
                ready: false, ...defaults.effects, ...defaults.theme, mode: "dark",
                shellReducedMotion: true, shellBlurXray: false,
                setValue(key, value, persist) { calls.push([key, persist]); this[key] = value; },
                save() { saves.push(snapshot(this)); }
            };
            const theme = {
                setMatugenScheme(value) {
                    target.matugenScheme = value;
                    palettes.push(value);
                    target.save();
                }
            };
            const record = {
                theme: { ...presets[4].theme, mode: "light" },
                effects: { ...presets[4].effects, shellReducedMotion: false, shellBlurXray: true },
                wallpaper: { path: "/unused" }
            };
            const tryApply = row => apply(row, schema, target, theme);
            const before = snapshot(target);
            const cold = tryApply(record);
            target.ready = true;
            const first = tryApply(record), repeat = tryApply(record);
            record.effects.shellFontScale = 1.26;
            const edited = tryApply(record);
            const undo = tryApply(before);
            console.log(JSON.stringify({
                results: [cold, first, repeat, edited, undo],
                allowed: calls.every(([k, persist]) => effectKeys.includes(k) && persist === false),
                restored: same(before, snapshot(target)), saves, palettes, mode: target.mode,
                reduced: target.shellReducedMotion, blur: target.shellBlurXray
            }));
        """)
        self.assertEqual(result["results"], [False, True, False, True, True])
        self.assertTrue(result["allowed"] and result["restored"] and result["reduced"])
        self.assertFalse(result["blur"])
        self.assertEqual(result["mode"], "dark")
        self.assertEqual(len(result["saves"]), 3)
        self.assertEqual(result["saves"][1]["effects"]["shellFontScale"], 1.26)
        self.assertEqual(result["palettes"], ["scheme-neutral", "scheme-content"])

    def test_nested_libraries_round_trip_and_restore_drops_generated_overrides(self):
        result = self.evaluate("""
            const user = {
                theme: {mode: "light", matugenScheme: "scheme-neutral"},
                effects: {shellDensityScale: 0.88, shellReducedMotion: true},
                plugins: {private: {keep: [2, 5]}}
            };
            const base = Engine.buildLayeredConfig(defaults, [{label: "declared", data: user}], {}).userBase;
            const saved = presets.map(({name, zh, theme, effects}, i) => ({
                name: i === 2 ? '<b>雨</b> "B"' : name + " · " + zh, theme, effects
            }));
            const edited = Engine.deepMerge(base, {...presets[3], interfaceStyles: {saved}});
            delete edited.name; delete edited.id; delete edited.zh;
            const diff = Engine.diffAgainstBase(edited, base);
            const text = Toml.stringify(diff);
            const restored = Schema.normalizeTree(Engine.deepMerge(base, Toml.parse(text)), schema, {}, []);
            const library = restored.interfaceStyles.saved;
            const reset = Engine.deepMerge(restored, {theme: base.theme, effects: base.effects});
            console.log(JSON.stringify({
                text, valid: validateLibrary(library, schema, false), records: library,
                inherited: restored.effects.shellReducedMotion, mode: restored.theme.mode,
                unchanged: Engine.deepEqual(restored.plugins, base.plugins),
                remaining: Engine.diffAgainstBase(reset, base)
            }));
        """, toml=True)
        restored = tomllib.loads(result["text"])
        self.assertEqual(restored["interfaceStyles"]["saved"], result["records"])
        self.assertEqual(len(result["records"]), 6)
        self.assertEqual(result["records"][2]["name"], '<b>雨</b> "B"')
        self.assertEqual(result["remaining"], {"interfaceStyles": {"saved": result["records"]}})
        self.assertTrue(result["valid"] and result["inherited"] and result["unchanged"])
        self.assertEqual(result["mode"], "light")
        self.assertNotIn("shellReducedMotion", restored["effects"])
        self.assertNotIn("plugins", restored)

    def test_clipboard_toml_has_exactly_one_portable_style_and_no_private_data(self):
        snippets = self.evaluate("""
            const records = presets.map(row => ({
                ...defaults.theme, ...defaults.effects, ...row, ...row.theme, ...row.effects,
                ready: true, name: "sensitive", wallpaper: {path: "/private"},
                shellReducedMotion: true, shellBlurXray: true
            }));
            const original = JSON.stringify(records);
            const fragments = records.map(record => serialize(record, schema, Toml));
            const custom = {...records[1], shellDensityScale: 0.895, shellContentTransparency: 1 - 0.9};
            console.log(JSON.stringify({
                fragments,
                unchanged: JSON.stringify(records) === original,
                custom: serialize(custom, schema, Toml),
                cold: serialize({...custom, ready: false}, schema, Toml),
                invalid: serialize({...custom, shellFontScale: NaN}, schema, Toml)
            }));
        """, toml=True)
        self.assertTrue(snippets["unchanged"])
        self.assertEqual(snippets["cold"], "")
        self.assertEqual(snippets["invalid"], "")
        custom = tomllib.loads(snippets["custom"])["effects"]
        self.assertEqual(custom["shellDensityScale"], 0.895)
        self.assertEqual(custom["shellContentTransparency"], 0.1)
        catalog = json.loads(PRESETS.read_text(encoding="utf-8"))
        for row, text in zip(catalog, snippets["fragments"], strict=True):
            self.assertTrue(text.startswith("[theme]"))
            self.assertEqual(tomllib.loads(text), {"theme": row["theme"], "effects": row["effects"]})
            self.assertNotIn("sensitive", text)
            self.assertNotIn("/private", text)

    def test_bad_records_do_not_write_or_disappear_on_unrelated_updates(self):
        result = self.evaluate(r"""
            const row = presets[1];
            const invalid = [
                {}, { ...row, theme: {matugenScheme: "unknown"} }, { ...row, effects: {} },
                ...[NaN, 1.51, -1, 2, true, null, "1.0"].map(value =>
                    ({...row, effects: {...row.effects, shellFontScale: value}})),
                { ...row, effects: {...row.effects, shellStrongText: 1} }
            ];
            let writes = 0;
            const target = {ready: true, setValue() { ++writes; }};
            const names = ["", null, 3, " ".repeat(6), "a".repeat(33), "x\ny", "b\u2028a"];
            const duplicate = [row, {...row, name: " ＢＬＯＯＭ "}];
            const invalidLibraries = [
                null, {}, [...invalid], duplicate, ...names.map(name => [{...row, name}]),
                Array.from({length: 9}, (_, i) => ({...row, name: "name" + i}))
            ];
            const raw = { interfaceStyles: { saved: invalidLibraries[3] }};
            const normalized = Schema.normalizeTree(raw, schema, {}, []);
            console.log(JSON.stringify({
                anyApplied: invalid.some(record => apply(record, schema, target, {})), writes,
                anyValid: invalidLibraries.some(rows => validateLibrary(rows, schema, false)),
                duplicateId: validateLibrary([row, {...presets[2], id: row.id}], schema, true),
                validAtLimit: validateLibrary(Array.from({length: 8}, (_, i) =>
                    ({...row, name: "name" + i})), schema, false),
                preserved: Engine.deepEqual(normalized.interfaceStyles, raw.interfaceStyles)
            }));
        """)
        self.assertFalse(result["anyApplied"] or result["anyValid"] or result["duplicateId"])
        self.assertEqual(result["writes"], 0)
        self.assertTrue(result["preserved"] and result["validAtLimit"])
