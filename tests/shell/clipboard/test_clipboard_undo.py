import importlib.util
import os
import subprocess
import sys
import unittest
from unittest.mock import patch

from tests.utils import SHELL_DIR, TempEnv

OPS = SHELL_DIR / "scripts" / "system" / "clipboard-ops.py"


class ClipboardUndoTests(unittest.TestCase):
    def setUp(self):
        self.ctx = self.enterContext(TempEnv())
        spec = importlib.util.spec_from_file_location("clipboard_ops", OPS)
        self.ops = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.ops)
        self.folder = self.ctx.home / "undo"
        self.folder.mkdir(mode=0o700)
        self.backup = self.folder / "last.bin"

    def test_cleanup_is_not_dispatched_as_a_successful_restore(self):
        service = (SHELL_DIR / "services" / "ClipboardService.qml").read_text(encoding="utf-8")
        processes = (SHELL_DIR / "services" / "ClipboardProcesses.qml").read_text(encoding="utf-8")
        self.assertIn('["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "expire-undo", root.undoDir, cutoff], true', service)
        self.assertIn('["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "clear", root.imageCacheDir, root.undoDir]', service)
        self.assertRegex(processes, r"if \(!expiryOnly\)\s+root.undoRestoreFinished")
        self.assertRegex(processes, r"if \(!undoRestoreProcess.expiryOnly\)\s+root.undoRestoreTimedOut")
        self.assertNotIn("lastUndoLabel", service)
        self.assertNotIn("_pendingDeleteLabel", service)

    @unittest.skipUnless(sys.platform.startswith("linux"), "uses Linux dir_fd and ownership checks")
    def test_cleanup_preserves_newer_files_and_never_follows_a_link(self):
        self.backup.write_bytes(b"synthetic")
        token = self.backup.stat().st_mtime_ns // 1_000_000
        args = [sys.executable, str(OPS), "expire-undo", str(self.folder)]
        for cutoff, should_exist in [(token - 1, True), (token, False), (token, False)]:
            proc = subprocess.run([*args, str(cutoff)], capture_output=True, check=True, timeout=10)
            self.assertEqual(proc.args, [*args, str(cutoff)])
            self.assertEqual((proc.stdout, proc.stderr), (b"", b""))
            self.assertEqual(self.backup.exists(), should_exist)
        other = self.ctx.home / "keep"
        other.write_bytes(b"private")
        self.backup.symlink_to(other)
        self.assertEqual(self.ops.expire_undo(self.folder, token + 5000), 1)
        self.assertTrue(self.backup.is_symlink())
        self.assertEqual(other.read_bytes(), b"private")
        linked_dir = self.ctx.home / "indirect"
        linked_dir.symlink_to(self.folder, target_is_directory=True)
        self.assertEqual(self.ops.expire_undo(linked_dir, token + 5000), 1)

    @unittest.skipUnless(sys.platform.startswith("linux"), "uses POSIX file ownership")
    def test_failed_backup_and_failed_clear_preserve_previous_undo(self):
        self.backup.write_bytes(b"old")
        other = self.folder / "keep"
        other.write_bytes(b"preserve")
        cache = self.ctx.home / ".cache"
        with patch.object(self.ops, "which", return_value="cliphist"), patch.object(
            self.ops.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, stdout=b"next")
        ) as run:
            with patch.object(self.ops.os, "replace", side_effect=OSError):
                self.assertEqual(self.ops.backup_delete(self.folder, "2", self.backup), 1)
            run.assert_called_once_with(["cliphist", "decode", "2"], capture_output=True, timeout=5)
            self.assertEqual(self.backup.read_bytes(), b"old")
            self.assertEqual(set(os.listdir(self.folder)), {"last.bin", "keep"})
            run.return_value = subprocess.CompletedProcess([], 1)
            self.assertEqual(self.ops.clear_cache(cache, self.folder), 1)
            self.assertEqual(self.backup.read_bytes(), b"old")
            run.return_value = subprocess.CompletedProcess([], 0)
            self.assertEqual(self.ops.clear_cache(cache, self.folder), 0)
            run.assert_called_with(["cliphist", "wipe"], capture_output=True, timeout=5)
            self.assertFalse(self.backup.exists())
            self.assertEqual(other.read_bytes(), b"preserve")
