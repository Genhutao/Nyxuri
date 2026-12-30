"""Preflight and replay portable selections against real, isolated configuration trees."""

import json
import os
import unittest
from pathlib import Path
from unittest.mock import patch

from nyxuri.deploy import engine, forms, profiles
from nyxuri.state import store
from tests.deploy.test_profiles import selection
from tests.deploy.test_transaction import _stage
from tests.utils import TempEnv


class TestProfileReplay(unittest.TestCase):
    def setUp(self):
        self.temp = self.enterContext(TempEnv())
        self.temp.env.shell_units_src = self.temp.home / "no-shell"
        _stage(self.temp, {"demo": {
            "manifest": (
                'packages = []\n'
                '[forms.layout]\ntarget = "nested/layout"\ndefault = "wide"\n'
                '[forms.color]\ntarget = "color"\ndefault = "plain"\n'
            ),
            "files": {
                "config": "stock", "nested/layout": "wide", "color": "plain",
                "__forms__/alt/config": "alternate", "__forms__/alt/new": "fresh",
                "__forms__/layout/wide": "wide", "__forms__/layout/slim": "slim",
                "__forms__/color/blue": "blue", "__forms__/color/green": "green",
            },
        }})
        self.live = self.temp.env.config_dir / "demo"
        self.layout = self.live / "nested/layout"
        self.alt = selection({"id": "demo", "form": "alt"})
        self.slim = selection({"id": "demo", "slots": {"layout": "slim"}})
        self.enterContext(patch.object(engine, "missing_packages", return_value=[]))
        self.enterContext(patch.object(engine, "render_templates"))
        self.enterContext(patch("nyxuri.deploy.templates.render_templates"))

    def seed(self, record, slots=None):
        data = {"plugins": {"demo": record}}
        if slots is not None:
            data["forms"] = {"demo": slots}
        store.store_path().write_text(json.dumps(data), encoding="utf-8")

    def test_export_and_plan_reject_partial_corruption_without_recovery_writes(self):
        self.live.mkdir()
        note = self.live / "notes"
        note.write_text("private")
        enabled = {"state": "enabled"}
        for record, slots in (
            (False, None), ({}, None), ({"state": "typo"}, None),
            ({**enabled, "files": ["config"]}, None), ({**enabled, "files": None}, None),
            ({**enabled, "files": {"config": 3}}, None), ({**enabled, "form": 42}, None),
            ({**enabled, "vault": []}, None), (enabled, []), (enabled, {"layout": 3}),
        ):
            with self.subTest(record=record, slots=slots):
                self.seed(record, slots)
                old_state = store.store_path().read_bytes()
                with self.assertRaises(ValueError):
                    profiles.plan(self.alt)
                with self.assertRaises(ValueError):
                    profiles.export_profile()
                self.assertEqual(store.store_path().read_bytes(), old_state)
                self.assertEqual(note.read_text(), "private")
        self.assertFalse(list(self.temp.env.state_dir.glob("state.json.corrupt-*")))

    def test_legacy_record_without_files_has_no_claim_to_personal_files(self):
        self.seed({"state": "enabled"})
        self.live.mkdir()
        (self.live / "config").write_text("edited")
        (self.live / "notes").write_text("private")
        self.assertEqual(profiles.export_profile(), selection({"id": "demo"}))
        self.assertEqual(profiles.plan(self.alt)["changes"], 1)
        with patch.object(forms, "write_active_form") as record:
            self.assertTrue(forms.use_form("demo", None, "alt"))
        self.assertEqual((self.live / "config").read_text(), "edited")
        self.assertEqual((self.live / "notes").read_text(), "private")
        self.assertEqual((self.live / "new").read_text(), "fresh")
        self.assertEqual(set(record.call_args.kwargs["files"]), {"new"})

    def test_invalid_snapshot_stops_even_a_direct_form_switch(self):
        self.seed({"state": "enabled", "files": ["config"]})
        with patch("nyxuri.deploy.atomic.atomic_replace_item") as swap:
            self.assertFalse(forms.use_form("demo", None, "alt"))
            swap.assert_not_called()

    def test_missing_local_variant_blocks_only_the_replays_that_will_run(self):
        self.seed({"state": "disabled"}, {"layout": "retired"})
        with self.assertRaisesRegex(ValueError, "retired"):
            profiles.plan(selection({"id": "demo"}))
        self.seed({"state": "enabled"}, {"layout": "retired"})
        with self.assertRaisesRegex(ValueError, "retired"):
            profiles.plan(self.alt)
        self.assertEqual(profiles.plan(selection({"id": "demo"}))["changes"], 0)
        self.assertFalse(self.live.exists())

    def test_only_the_replaced_axis_skips_replay_during_activation(self):
        self.seed({"state": "disabled"}, {"layout": "retired", "color": "blue"})
        preview = profiles.plan(self.slim)
        item = preview["items"][0]
        self.assertEqual(item["slots"], {"layout": "slim"})
        self.assertEqual(item["replay"], {"color": "blue"})
        self.assertIn("color → blue", "\n".join(profiles.plan_lines(preview)))
        with patch.object(store, "set_plugin"), patch.object(forms, "set_form_slot") as write:
            steps = engine.plugin_on("demo", defer_slots=frozenset(item["slots"]))
            self.assertTrue(all(step.ok for step in steps), steps)
            write.assert_not_called()
        self.assertEqual((self.live / "color").read_text(), "blue")
        self.assertEqual(self.layout.read_text(), "wide")
        self.seed({"state": "disabled"}, {"layout": "retired", "color": "green"})
        self.assertNotEqual(profiles.plan(self.slim), preview)

    def test_default_slot_needs_no_replay_or_variant_file(self):
        self.seed({"state": "disabled"}, {"color": "plain"})
        item = profiles.plan(self.slim)["items"][0]
        self.assertEqual(item["replay"], {})

    def test_slot_swap_refuses_a_live_directory_or_mount(self):
        self.seed({"state": "enabled"})
        self.layout.mkdir(parents=True)
        note = self.layout / "notes"
        note.write_text("private")
        with self.assertRaisesRegex(ValueError, "layout"):
            profiles.plan(self.slim)
        self.assertFalse(forms.use_form("demo", "layout", "slim"))
        self.assertEqual(note.read_text(), "private")
        with patch("os.path.ismount", side_effect=lambda p: Path(p) == self.live):
            with self.assertRaisesRegex(ValueError, "color"):
                profiles.plan(selection({"id": "demo", "slots": {"color": "blue"}}))
            self.assertFalse(forms.use_form("demo", "color", "blue"))

    def test_slot_swap_checks_the_archive_before_restoring_it(self):
        self.seed({"state": "disabled"}, {"layout": "slim"})
        archive = engine.vault_dir("demo") / "nested/layout"
        archive.mkdir(parents=True)
        (archive / "notes").write_text("private")
        with self.assertRaisesRegex(ValueError, "layout"):
            profiles.plan(selection({"id": "demo"}))
        self.assertEqual((archive / "notes").read_text(), "private")
        self.assertFalse(self.live.exists())

    def test_profile_declines_a_custom_file_but_direct_use_is_still_explicit(self):
        self.seed({"state": "enabled"})
        self.layout.parent.mkdir(parents=True)
        self.layout.write_text("wide")
        preview = profiles.plan(self.slim)
        self.layout.write_text("personal edits")
        with self.assertRaisesRegex(ValueError, "nested/layout"):
            profiles.plan(self.slim)
        if os.name == "posix":
            with self.assertRaisesRegex(ValueError, "nested/layout"):
                profiles.apply(preview)
        self.assertEqual(self.layout.read_text(), "personal edits")
        with patch.object(forms, "set_form_slot") as record:
            self.assertTrue(forms.use_form("demo", "layout", "slim"))
            record.assert_called_once_with("demo", "layout", "slim")
        self.assertEqual(self.layout.read_text(), "slim")

    def test_implicit_replay_cannot_overwrite_a_custom_archived_slot(self):
        self.seed({"state": "disabled"}, {"layout": "slim"})
        archived = engine.vault_dir("demo") / "nested/layout"
        archived.parent.mkdir(parents=True)
        archived.write_text("changed since selecting slim")
        with self.assertRaisesRegex(ValueError, "vault/demo/nested/layout"):
            profiles.plan(selection({"id": "demo"}))
        self.assertEqual(archived.read_text(), "changed since selecting slim")
        self.assertFalse(self.live.exists())

    def test_recognizes_rendered_templates_active_forms_and_older_file_snapshots(self):
        self.seed({"state": "enabled", "form": "alt"})
        self.layout.parent.mkdir(parents=True)
        root = self.temp.env.plugins_src / "demo"
        (root / "nested/layout").write_text("path=/home/user/projects")
        self.layout.write_text(f"path={self.temp.home}/projects")
        self.assertEqual(profiles.plan(self.slim)["changes"], 1)
        alternate = root / "__forms__/alt/nested/layout"
        alternate.parent.mkdir()
        alternate.write_text("from the active whole form")
        self.layout.write_text(alternate.read_text())
        self.assertEqual(profiles.plan(self.slim)["changes"], 1)
        self.layout.write_text("managed by an older version")
        self.seed({"state": "enabled", "files": {"nested/layout": engine.hash_file(self.layout)}})
        self.assertEqual(profiles.plan(self.slim)["changes"], 1)

    @unittest.skipUnless(os.name == "posix", "Requires filesystem symlinks")
    def test_dangling_slot_link_is_not_replaced(self):
        self.seed({"state": "enabled"})
        self.layout.parent.mkdir(parents=True)
        self.layout.symlink_to("private")
        with self.assertRaisesRegex(ValueError, "layout"):
            profiles.plan(self.slim)
        self.assertFalse(forms.use_form("demo", "layout", "slim"))
        self.assertEqual(os.readlink(self.layout), "private")

    @unittest.skipUnless(os.name == "posix", "Desktop activation is POSIX-only")
    def test_profile_replaces_retired_slot_after_enable_and_after_whole_swap(self):
        for state in ("disabled", "enabled"):
            with self.subTest(state=state):
                self.seed({"state": state, "form": "default", "files": {}},
                          {"layout": "retired", "color": "green"})
                request = self.slim if state == "disabled" else selection(
                    {"id": "demo", "form": "alt", "slots": {"layout": "slim"}})
                with patch.object(forms, "_apply_slot", wraps=forms._apply_slot) as swap:
                    steps = profiles.apply(profiles.plan(request))
                self.assertTrue(all(step.ok for step in steps), steps)
                self.assertEqual([call.args[1:] for call in swap.call_args_list],
                                 [("color", "green"), ("layout", "slim")])
                self.assertEqual(self.layout.read_text(), "slim")
                self.assertEqual((self.live / "color").read_text(), "green")
                self.assertEqual(store.get_form_slots("demo"), {"layout": "slim", "color": "green"})
                self.assertEqual(profiles.plan(request)["changes"], 0)
