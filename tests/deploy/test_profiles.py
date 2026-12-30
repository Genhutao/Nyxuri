"""Exercise actual portable files and the existing deployment path in isolation."""

import contextlib
import base64
import io
import json
import os
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

from nyxuri import cli
from nyxuri.deploy import catalog, engine, profiles
from nyxuri.state import store
from tests.deploy.test_transaction import _stage
from tests.utils import TempEnv


def selection(*items):
    return {"schemaVersion": 1, "plugins": list(items)}


class ProfileTest(unittest.TestCase):
    def setUp(self):
        self.temp = self.enterContext(TempEnv())
        self.path = self.temp.home / "工作区.json"

    def run_cli(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with patch.object(sys, "argv", ["nyxuri", *args]), contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(err), self.assertRaises(SystemExit) as exit_info:
            cli.main()
        return exit_info.exception.code, out.getvalue(), err.getvalue()

    def test_readonly_routes_skip_lock_and_install(self):
        data = selection({"id": "niri", "slots": {"layout": "compact"}},
                         {"id": "kitty", "form": "transparent"})
        profiles.write_profile(self.path, data)
        with patch.object(cli, "acquire_lock") as lock, patch.object(cli, "ensure_nyxuri_symlink") as link, \
                patch.object(engine, "missing_packages") as packages:
            code, output, err = self.run_cli("profile", "plan", str(self.path), "--json")
            self.assertEqual((code, err), (0, ""))
            report = json.loads(output)
            self.assertEqual(report["changes"], 2)
            self.assertEqual(report["items"][0]["slots"], {"layout": "compact"})
            self.assertEqual(report["items"][1]["target"], "~/.config/kitty")
            self.assertEqual(self.run_cli("LIST", "--json")[0], 0)
            lock.assert_not_called()
            link.assert_not_called()
            packages.assert_not_called()
        self.assertFalse(store.store_path().exists())

    def test_file_roundtrip_never_overwrites_or_embeds_state(self):
        store.store_path().write_text(json.dumps({
            "plugins": {
                "kitty": {"state": "enabled", "form": "transparent", "files": {"secret": "hash"}},
                "niri": {"state": "enabled"}, "unused": {"state": "disabled"},
            },
            "forms": {"niri": {"layout": "compact"}},
            "sources": {"kitty": {"url": "private"}},
        }), encoding="utf-8")
        self.assertEqual(self.run_cli("profile", "export", str(self.path))[0], 0)
        data = profiles.load_profile(self.path)
        self.assertEqual(data, selection({"id": "kitty", "form": "transparent"},
                                         {"id": "niri", "slots": {"layout": "compact"}}))
        self.assertEqual(profiles.plan(data)["changes"], 0)
        with self.assertRaises(FileExistsError):
            profiles.write_profile(self.path, selection())
        self.assertEqual(profiles.load_profile(self.path), data)

    def test_declines_invalid_inputs_before_deployment(self):
        files = [
            "{", '{"schemaVersion":1,"plugins":[],"plugins":[]}', "[]" * 2000,
            " " * (profiles.MAX_BYTES + 1), '{"plugins":[],"schemaVersion":true}',
            json.dumps(selection({"id": "../kitty"})), json.dumps(selection({"id": "a\\b"})),
            json.dumps(selection({"id": "kitty"}, {"id": "kitty"})),
            json.dumps(selection({"id": "kitty", "url": "file:///tmp/demo"})),
            json.dumps(selection({"id": "kitty", "slots": []})),
            json.dumps(selection({"id": "foo\x1b[31m"})), json.dumps(selection({"id": 12})),
            json.dumps(selection({"id": "kitty", "form": "not-present"})),
            json.dumps(selection({"id": "shell.dock", "form": "default"})),
            json.dumps(selection({"id": "niri", "slots": {"layout": "bad"}})),
            json.dumps(selection({"id": "niri", "slots": {"unknown": "bad"}})),
            json.dumps(selection({"id": "niri"}, {"id": "missing-plugin"})),
        ]
        with patch.object(engine, "plugin_on") as enable:
            for contents in files:
                with self.subTest(length=len(contents), sample=contents[:80]):
                    self.path.write_text(contents, encoding="utf-8")
                    with self.assertRaises((ValueError, KeyError)):
                        profiles.plan(profiles.load_profile(self.path))
            enable.assert_not_called()

    def test_local_dependency_disclosure_does_not_scan_unrelated_plugins(self):
        _stage(self.temp, {
            "first": {"manifest": 'dependencies = ["shared"]'},
            "second": {"manifest": 'dependencies = ["shared"]'},
            "shared": {"files": {"config": "line"}},
            "unused": {"manifest": 'dependencies = ["loop"]'},
            "loop": {"manifest": 'dependencies = ["unused"]'},
        })
        with patch.object(catalog, "load_plugin", wraps=catalog.load_plugin) as load, \
                patch.object(catalog, "plugin_ids", side_effect=AssertionError("full scan")):
            preview = profiles.plan(selection({"id": "first"}, {"id": "second"}))
            self.assertEqual([p["id"] for p in preview["items"]], ["shared", "first", "second"])
            self.assertTrue(preview["items"][0]["dependency"])
            self.assertEqual(load.call_count, 3)
        self.assertEqual(engine.plan_on("first"), ["shared", "first"])
        with self.assertRaises(ValueError):
            profiles.plan(selection({"id": "unused"}))

    def test_missing_dependency_cannot_be_silently_imported(self):
        _stage(self.temp, {"demo": {"manifest": 'dependencies = ["gone"]'}})
        with self.assertRaisesRegex(KeyError, "gone"):
            profiles.plan(selection({"id": "demo"}))
        self.assertEqual(engine.plan_on("demo"), ["demo"])

    def test_studio_omits_external_sources(self):
        extra = self.temp.env.data_dir / "plugins" / "personal"
        extra.mkdir(parents=True, exist_ok=True)
        with patch.object(store, "read_state", side_effect=AssertionError("personal state")):
            items = {m["id"]: m for m in profiles.studio_catalog()}
        self.assertNotIn("personal", items)
        self.assertIn("transparent", items["kitty"]["forms"])
        self.assertIn("compact", items["niri"]["slots"]["layout"]["variants"])
        self.assertIn("shell.launcher", items)

    def test_external_plugin_plan_displays_actual_destination(self):
        extra = self.temp.env.data_dir / "plugins" / "personal"
        extra.mkdir(parents=True)
        (extra / "manifest.toml").write_text(
            'schemaVersion = 1\nid = "personal"\nkinds = ["config"]\npackages = []\n')
        (extra / "main.conf").write_text("value=1")
        item = profiles.plan(selection({"id": "personal"}))["items"][0]
        self.assertEqual(item["origin"], "third-party")
        self.assertEqual(item["target"], "~/.config/nyxuri/plugins/personal")

    @unittest.skipUnless(os.name == "posix", "Desktop activation is POSIX-only")
    def test_frozen_local_form_cannot_adopt_a_user_directory(self):
        _stage(self.temp, {"demo": {"files": {"main": "stock"}}})
        dest = self.temp.home / ".config/demo"
        dest.mkdir(parents=True)
        (dest / "personal.md").write_text("mine")
        store.set_plugin("demo", state="disabled", form="gone")
        with self.assertRaisesRegex(ValueError, "gone"):
            profiles.plan(selection({"id": "demo"}))
        with patch.object(engine, "missing_packages", return_value=[]):
            result = engine.plugin_on("demo")
        self.assertFalse(result[-1].ok)
        self.assertEqual(store.get_plugin("demo")["state"], "disabled")
        self.assertEqual((dest / "personal.md").read_text(), "mine")
        explicit = profiles.plan(selection({"id": "demo", "form": "default"}))
        self.assertEqual(explicit["items"][0]["form"], "default")

    def test_studio_generates_one_offline_page_with_escaped_manifest_data(self):
        output = self.temp.home / "Studio.html"
        samples = profiles.studio_catalog()
        samples[0]["label"] = "</script><b>unexpected</b>"
        with patch.object(profiles, "studio_catalog", return_value=samples), \
                patch.object(cli, "acquire_lock") as lock:
            result, _, error = self.run_cli("profile", "studio", str(output))
            self.assertEqual((result, error), (0, ""))
            self.assertEqual(self.run_cli("profile", "studio", str(output))[0], 2)
            lock.assert_not_called()
        page = output.read_text(encoding="utf-8")
        self.assertIn("connect-src 'none'", page)
        self.assertNotIn(samples[0]["label"], page)
        self.assertNotIn("/* SCRIPT */", page)
        self.assertNotIn("/* STYLES */", page)
        data = json.loads(page.split('type="application/json">', 1)[1].split("</script>", 1)[0])
        self.assertEqual(data["catalog"][0]["label"], samples[0]["label"])
        self.assertIn("Mod+Return", [row["keys"] for row in data["shortcuts"]])
        self.assertEqual(set(data["scenes"]), {"vesper", "dawn", "valley"})
        for name, url in data["scenes"].items():
            with self.subTest(scene=name):
                header, content = url.split(",", 1)
                self.assertEqual(header, "data:image/webp;base64")
                decoded = base64.b64decode(content, validate=True)
                self.assertEqual(decoded[8:12], b"WEBP")
                asset = Path(__file__).parents[2] / "shell/commons/assets/scenes" / f"{name}.webp"
                self.assertEqual(decoded, asset.read_bytes())

    def test_transfer_refuses_unreadable_state_without_recovery_writes(self):
        path = store.store_path()
        path.write_bytes(b"bad state")
        before = list(path.parent.iterdir())
        for operation in [profiles.export_profile, lambda: profiles.plan(selection({"id": "niri"}))]:
            with self.assertRaisesRegex(ValueError, "state.json"):
                operation()
        self.assertEqual(list(path.parent.iterdir()), before)
        self.assertEqual(path.read_bytes(), b"bad state")

    @unittest.skipUnless(os.name == "posix", "Desktop activation is POSIX-only")
    def test_apply_form_on_first_install_and_skip_on_resume(self):
        _stage(self.temp, {"demo": {"files": {"demo.conf": "stock", "__forms__/alt/demo.conf": "alt"}}})
        request = selection({"id": "demo", "form": "alt"})
        preview = profiles.plan(request)
        with patch.object(engine, "missing_packages", return_value=[]), \
                patch.object(engine, "snapshot_files", wraps=engine.snapshot_files) as snapshot:
            steps = profiles.apply(preview)
            self.assertTrue(steps and all(s.ok for s in steps), steps)
            snapshot.assert_called_once()
            self.assertEqual((self.temp.home / ".config/demo/demo.conf").read_text(), "alt")
            self.assertEqual(store.get_plugin("demo")["form"], "alt")
            with self.assertRaises(ValueError):
                profiles.apply(preview)
            self.assertEqual(profiles.apply(profiles.plan(request)), [])
            self.assertEqual(profiles.export_profile(), request)

    @unittest.skipUnless(os.name == "posix", "Desktop activation is POSIX-only")
    def test_failed_swap_cannot_publish_the_requested_choice(self):
        _stage(self.temp, {"demo": {"files": {"item": "default", "__forms__/alt/item": "alt"}}})
        with patch.object(engine, "missing_packages", return_value=[]), \
                patch("nyxuri.deploy.apply.atomic_replace_item", return_value=False):
            steps = engine.plugin_on("demo", form="alt")
        self.assertFalse(steps[-1].ok)
        self.assertIsNone(store.get_plugin("demo"))

    @unittest.skipUnless(os.name == "posix", "Desktop activation is POSIX-only")
    def test_cancel_and_tampered_preview_do_not_apply(self):
        profiles.write_profile(self.path, selection({"id": "shell.launcher"}))
        with patch.object(cli, "acquire_lock"), patch.object(cli, "init_logger"), \
                patch.object(cli, "ensure_nyxuri_symlink"), patch.object(cli, "prompt_confirm", return_value=False) as confirm, \
                patch.object(engine, "plugin_on") as enable:
            self.assertEqual(self.run_cli("profile", "apply", str(self.path))[0], 1)
            confirm.assert_called_once_with("cli_confirm_profile", "n", destructive=True)
            preview = profiles.plan(profiles.load_profile(self.path))
            preview["items"][0]["id"] = "something-else"
            with self.assertRaises(ValueError):
                profiles.apply(preview)
            enable.assert_not_called()

    @unittest.skipUnless(os.name == "posix", "Desktop activation is POSIX-only")
    def test_failure_stops_remaining_plugins_and_allows_resume(self):
        _stage(self.temp, {name: {"files": {"demo.conf": name}} for name in ("one", "two", "three")})
        request = selection(*({"id": name} for name in ("one", "two", "three")))
        with patch.object(engine, "missing_packages", side_effect=lambda m: ["dep"] if m.id == "two" else []):
            steps = profiles.apply(profiles.plan(request))
        self.assertEqual([(s.plugin, s.ok) for s in steps], [("one", True), ("two", False)])
        self.assertEqual(profiles.plan(request)["changes"], 2)
        self.assertIsNone(store.get_plugin("three"))

    @unittest.skipUnless(os.name == "posix", "Desktop activation is POSIX-only")
    def test_whole_form_change_keeps_local_edits_without_adopting_them(self):
        self.enterContext(patch.object(engine, "missing_packages", return_value=[]))
        _stage(self.temp, {"demo": {"files": {
            "unchanged": "one", "personal": "initial",
            "__forms__/alt/unchanged": "two", "__forms__/alt/personal": "upstream",
        }}})
        first = selection({"id": "demo"})
        self.assertTrue(profiles.apply(profiles.plan(first))[0].ok)
        root = self.temp.home / ".config/demo"
        (root / "personal").write_text("mine")
        (root / "notes").write_text("extra")
        second = selection({"id": "demo", "form": "alt"})
        self.assertTrue(profiles.apply(profiles.plan(second))[0].ok)
        self.assertEqual((root / "personal").read_text(), "mine")
        self.assertEqual((root / "notes").read_text(), "extra")
        self.assertEqual((root / "unchanged").read_text(), "two")
        self.assertEqual(set(store.get_plugin("demo")["files"]), {"unchanged"})
        self.assertEqual(engine.audit_plugins("demo")["demo"], "Synced")
        for form in ("default", "alt", "default"):
            next_form = selection({"id": "demo", "form": form})
            self.assertTrue(profiles.apply(profiles.plan(next_form))[0].ok)
            self.assertEqual((root / "personal").read_text(), "mine")
            self.assertEqual((root / "notes").read_text(), "extra")
            self.assertNotIn("personal", store.get_plugin("demo")["files"])
        self.assertTrue(engine.plugin_on("demo", form="alt")[0].ok)
        self.assertEqual((root / "personal").read_text(), "mine")

    @unittest.skipUnless(os.name == "posix", "Desktop activation is POSIX-only")
    def test_slot_swap_preserves_unrelated_drift_and_user_ownership(self):
        self.enterContext(patch.object(engine, "missing_packages", return_value=[]))
        _stage(self.temp, {"demo": {
            "manifest": '[forms.layout]\ntarget = "nested/layout"\ndefault = "full"\n',
            "files": {"nested/layout": "wide", "other": "initial",
                      "__forms__/layout/full": "wide", "__forms__/layout/slim": "narrow"},
        }})
        self.assertTrue(profiles.apply(profiles.plan(selection({"id": "demo"})))[0].ok)
        root = self.temp.home / ".config/demo"
        before = store.get_plugin("demo")["files"]
        (root / "other").write_text("mine")
        request = selection({"id": "demo", "slots": {"layout": "slim"}})
        self.assertTrue(profiles.apply(profiles.plan(request))[0].ok)
        after = store.get_plugin("demo")["files"]
        self.assertEqual(before["other"], after["other"])
        self.assertNotIn("nested/layout", before)
        self.assertNotIn("nested/layout", after)
        self.assertEqual(store.get_form_slots("demo"), {"layout": "slim"})
        self.assertEqual((root / "nested/layout").read_text(), "narrow")
        self.assertEqual(engine.audit_plugins("demo")["demo"], "Drifted")
        (root / "other").write_text("initial")
        self.assertEqual(engine.audit_plugins("demo")["demo"], "Synced")
