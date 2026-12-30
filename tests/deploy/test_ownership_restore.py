"""Round-trip user edits, shared directory trees and collisions in an isolated HOME."""

import os
import unittest
from unittest.mock import patch

from nyxuri.deploy import engine, forms
from nyxuri.state import store
from tests.deploy.test_transaction import _stage
from tests.utils import TempEnv


class TestOwnershipRestore(unittest.TestCase):
    def setUp(self):
        self.ctx = self.enterContext(TempEnv())
        self.ctx.env.shell_units_src = self.ctx.home / "empty-shell"
        self.enterContext(patch.object(engine, "missing_packages", return_value=[]))
        self.enterContext(patch.object(engine, "render_templates"))
        self.enterContext(patch("nyxuri.deploy.templates.render_templates"))
        self.dest = self.ctx.env.config_dir / "demo"
        self.vault = engine.vault_dir("demo")
        self.recovery = self.ctx.env.state_dir / "recovered" / "vault"

    def deploy(self, manifest="", files=None):
        _stage(self.ctx, {"demo": {
            "manifest": manifest,
            "files": files or {"demo.conf": "stock"},
        }})
        self.enable()

    def enable(self):
        self.assertEqual(engine.plugin_on("demo"), [engine.Step("demo", True, "enabled")])

    def disable(self):
        steps = engine.plugin_off("demo")
        self.assertEqual([s.ok for s in steps], [True], steps)
        return steps[0].detail

    def test_off_keeps_the_last_edited_file_after_a_form_switch(self):
        self.deploy(files={"demo.conf": "stock", "__forms__/alt/demo.conf": "variant"})
        config = self.dest / "demo.conf"
        config.write_text("local")
        self.assertTrue(forms.use_form("demo", None, "alt"))
        self.assertEqual(config.read_text(), "local")
        self.assertEqual(store.get_plugin("demo")["files"], {})
        for _ in range(2):
            self.assertIn("foreign-left: demo.conf", self.disable())
            self.assertEqual(config.read_text(), "local")

    def test_off_keeps_children_when_a_managed_file_becomes_a_directory(self):
        self.deploy()
        replaced = self.dest / "demo.conf"
        replaced.unlink()
        replaced.mkdir()
        note = replaced / "notes"
        note.write_text("private")
        self.assertIn("foreign-left: demo.conf/notes", self.disable())
        self.assertEqual(note.read_text(), "private")

    def test_failed_drift_archive_leaves_the_edit_and_state_intact(self):
        self.deploy()
        config = self.dest / "demo.conf"
        config.write_text("local")
        self.vault.mkdir(parents=True)
        (self.vault / ".drift").write_text("occupied")
        before = store.get_plugin("demo")
        with self.assertRaises(OSError):
            engine.plugin_off("demo")
        self.assertEqual(store.get_plugin("demo"), before)
        self.assertEqual(config.read_text(), "local")
        self.assertEqual((self.vault / ".drift").read_text(), "occupied")

    @unittest.skipUnless(os.name == "posix", "requires symlinks")
    def test_single_file_replaced_by_a_dangling_link_archives_the_link(self):
        self.deploy('target = "demo.conf"\n')
        config = self.ctx.env.config_dir / "demo.conf"
        config.unlink()
        config.symlink_to("private.conf")
        self.assertIn("drift-archived: 1", self.disable())
        self.assertFalse(config.is_symlink())
        backups = list(self.vault.glob(".drift/*/demo.conf"))
        self.assertEqual([os.readlink(path) for path in backups], ["private.conf"])

    @unittest.skipUnless(os.name == "posix", "requires symlinks")
    def test_off_does_not_follow_a_directory_replaced_with_a_link(self):
        self.deploy(files={"nested/config": "stock"})
        nested = self.dest / "nested"
        elsewhere = self.ctx.home / "elsewhere"
        nested.rename(elsewhere)
        nested.symlink_to(elsewhere, target_is_directory=True)
        self.assertIn("foreign-left: nested", self.disable())
        self.assertTrue(nested.is_symlink())
        self.assertEqual((elsewhere / "config").read_text(), "stock")

    def test_nested_preserve_and_custom_restore_alongside_foreign_files(self):
        self.deploy('preserve = ["nested/prefs"]\n')
        nested = self.dest / "nested"
        nested.mkdir()
        (nested / "prefs").write_text("saved")
        (nested / "extra__custom__").write_text("saved too")
        (nested / "notes").write_text("private")
        self.assertIn("foreign-left: nested/notes", self.disable())
        self.assertEqual((self.vault / "nested/prefs").read_text(), "saved")
        self.enable()
        self.assertEqual((nested / "notes").read_text(), "private")
        self.assertEqual((nested / "prefs").read_text(), "saved")
        self.assertEqual((nested / "extra__custom__").read_text(), "saved too")
        self.assertEqual(set(store.get_plugin("demo")["files"]), {"demo.conf"})
        self.assertFalse(self.vault.exists())
        self.assertFalse(self.recovery.exists())

    def test_saved_tree_merges_and_preserves_both_versions_on_collision(self):
        self.deploy('preserve = ["runtime"]\n')
        runtime = self.dest / "runtime/nested"
        runtime.mkdir(parents=True)
        (runtime / "prefs").write_text("archived")
        (runtime / "theme").write_text("saved")
        self.disable()
        runtime.mkdir(parents=True)
        (runtime / "prefs").write_text("newer")
        (runtime / "notes").write_text("private")
        self.enable()
        self.assertEqual((runtime / "prefs").read_text(), "newer")
        self.assertEqual((runtime / "theme").read_text(), "saved")
        self.assertEqual((runtime / "notes").read_text(), "private")
        self.assertFalse(self.vault.exists())
        backups = list(self.recovery.glob("*/demo/runtime/nested/prefs"))
        self.assertEqual([p.read_text() for p in backups], ["archived"])

    def test_preserved_tree_includes_custom_files_without_self_collision(self):
        self.deploy('preserve = ["runtime", "runtime/nested/prefs"]\n')
        runtime = self.dest / "runtime/nested"
        runtime.mkdir(parents=True)
        (runtime / "prefs").write_text("prefs")
        (runtime / "__custom__.conf").write_text("personal")
        self.assertIn("archived: 1", self.disable())
        self.assertEqual((self.vault / "runtime/nested/__custom__.conf").read_text(), "personal")
        self.enable()
        self.assertEqual((runtime / "__custom__.conf").read_text(), "personal")
        self.assertEqual((runtime / "prefs").read_text(), "prefs")
        self.assertFalse(self.recovery.exists())

    def test_collisions_at_the_same_instant_keep_every_copy(self):
        self.deploy()
        live = self.dest / "__custom__"
        saved = self.vault / "__custom__"
        live.write_text("live")
        with patch.object(engine, "datetime") as clock:
            clock.now.return_value.strftime.return_value = "same-tick"
            for text in ("first", "second"):
                self.vault.mkdir(parents=True)
                saved.write_text(text)
                engine._vault_restore("demo", self.dest)
        self.assertEqual(live.read_text(), "live")
        copies = list(self.recovery.glob("*/demo/__custom__"))
        self.assertCountEqual([p.read_text() for p in copies], ["first", "second"])

    def test_blocked_recovery_leaves_both_originals_in_place_in_either_direction(self):
        self.deploy()
        live = self.dest / "__custom__"
        saved = self.vault / "__custom__"
        self.vault.mkdir(parents=True)
        live.write_text("live")
        saved.write_text("saved")
        self.recovery.parent.mkdir()
        self.recovery.write_text("occupied")
        with self.assertRaises(OSError):
            engine._move_into_vault(live, saved)
        with self.assertRaises(OSError):
            engine._vault_restore("demo", self.dest)
        self.assertEqual(live.read_text(), "live")
        self.assertEqual(saved.read_text(), "saved")
        self.assertEqual(self.recovery.read_text(), "occupied")

    @unittest.skipUnless(os.name == "posix", "requires symlinks")
    def test_archive_does_not_follow_a_link_to_find_a_nested_preserve_entry(self):
        self.deploy('preserve = ["nested/prefs"]\n')
        elsewhere = self.ctx.home / "elsewhere"
        elsewhere.mkdir()
        (elsewhere / "prefs").write_text("private")
        (self.dest / "nested").symlink_to(elsewhere, target_is_directory=True)
        self.assertIn("foreign-left: nested", self.disable())
        self.assertEqual((elsewhere / "prefs").read_text(), "private")
        self.assertFalse(self.vault.exists())

    @unittest.skipUnless(os.name == "posix", "requires symlinks")
    def test_an_archived_link_cannot_be_a_parent_for_a_new_archive(self):
        self.deploy()
        live = self.dest / "__custom__"
        live.write_text("live")
        elsewhere = self.ctx.home / "elsewhere"
        elsewhere.mkdir()
        self.vault.mkdir(parents=True)
        (self.vault / "nested").symlink_to(elsewhere, target_is_directory=True)
        with self.assertRaises(ValueError):
            engine._move_into_vault(live, self.vault / "nested/prefs")
        self.assertEqual(live.read_text(), "live")
        self.assertEqual(list(elsewhere.iterdir()), [])

    @unittest.skipUnless(os.name == "posix", "requires symlinks")
    def test_restore_does_not_merge_into_a_live_directory_symlink(self):
        self.deploy('preserve = ["nested/prefs"]\n')
        nested = self.dest / "nested"
        nested.mkdir()
        (nested / "prefs").write_text("archived")
        self.disable()
        elsewhere = self.ctx.home / "elsewhere"
        elsewhere.mkdir()
        self.dest.mkdir()
        nested.symlink_to(elsewhere, target_is_directory=True)
        engine._vault_restore("demo", self.dest)
        self.assertTrue(nested.is_symlink())
        self.assertEqual(list(elsewhere.iterdir()), [])
        backups = list(self.recovery.glob("*/demo/nested/prefs"))
        self.assertEqual([p.read_text() for p in backups], ["archived"])
