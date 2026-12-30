"""Cross-platform source archive checks without a real checkout or user state."""

from __future__ import annotations

import importlib.util
import io
from pathlib import Path
import tarfile
import unittest
from unittest.mock import patch

from tests.utils import TempEnv


_PATH = Path(__file__).resolve().parents[2] / "packaging" / "portable.py"
_SPEC = importlib.util.spec_from_file_location("nyxuri_portable", _PATH)
portable = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(portable)


class TestPortableArchive(unittest.TestCase):
    def setUp(self):
        env = TempEnv()
        self.enterContext(env)
        self.root = env.home.resolve() / "source"
        self.root.mkdir()
        self.enterContext(patch.object(portable, "ROOT", self.root))

    def test_preserves_git_modes_links_and_binary_data(self):
        (self.root / "plugin").mkdir()
        (self.root / "plugin" / "link").write_bytes(b"../tool\r\n")
        (self.root / "tool").write_bytes(b"#!/bin/sh\r\nexit 0\r\n")
        (self.root / "binary").write_bytes(b"\0\r\n")
        buffer = io.BytesIO()
        with tarfile.open(fileobj=buffer, mode="w") as archive:
            for name, mode in [("tool", "100755"), ("plugin/link", "120000"), ("binary", "100644")]:
                portable.add_source(archive, name, mode, 12)
            portable.add_source(archive, "deleted", "100644", 12)
        buffer.seek(0)
        with tarfile.open(fileobj=buffer) as archive:
            self.assertEqual(archive.getnames(), ["Nyxuri/tool", "Nyxuri/plugin/link", "Nyxuri/binary"])
            self.assertEqual(archive.getmember("Nyxuri/tool").mode, 0o755)
            self.assertEqual(archive.getmember("Nyxuri/binary").mode, 0o644)
            self.assertEqual(archive.extractfile("Nyxuri/tool").read(), b"#!/bin/sh\nexit 0\n")
            self.assertEqual(archive.extractfile("Nyxuri/binary").read(), b"\0\r\n")
            link = archive.getmember("Nyxuri/plugin/link")
            self.assertTrue(link.issym())
            self.assertEqual(link.linkname, "../tool")
            self.assertEqual(link.mtime, 12)

    def test_unsafe_source_or_link_never_added(self):
        with tarfile.open(fileobj=io.BytesIO(), mode="w") as archive:
            for name in ("", "/file", "../file", "x/../file", r"..\file", "C:/file"):
                with self.subTest(name=name), self.assertRaises(ValueError):
                    portable.add_source(archive, name, "100644", 0)
            for target in ("", "/etc/passwd", "../file", "x/../../y", "C:/file", r"x\y", "bad\0end"):
                (self.root / "link").write_bytes(target.encode())
                with self.subTest(target=target), self.assertRaises(ValueError):
                    portable.add_source(archive, "link", "120000", 0)
            self.assertFalse(archive.getmembers())

    def test_untracked_requires_opt_in_and_conflicts_stop(self):
        def fake_git(*args):
            return b"local.txt\0" if "--others" in args else b"100644 abc 0\ttracked.txt\0"
        with patch.object(portable, "git", fake_git):
            self.assertEqual(portable.source_paths(False), {"tracked.txt": "100644"})
            self.assertIn("local.txt", portable.source_paths(True))
        with patch.object(portable, "git", return_value=b"100644 abc 2\tconflict.txt\0"):
            with self.assertRaises(ValueError):
                portable.source_paths(True)

    def test_refuses_to_overwrite_any_existing_delivery(self):
        target = self.root / portable.STUDIO
        target.write_bytes(b"personal")
        with patch.object(portable, "git", return_value=b"0"), \
                patch.object(portable, "source_paths", return_value={"nyxuri/studio/index.html": "100644"}):
            with self.assertRaises(FileExistsError):
                portable.build(self.root)
        self.assertEqual(target.read_bytes(), b"personal")
        self.assertEqual(list(self.root.iterdir()), [target])
