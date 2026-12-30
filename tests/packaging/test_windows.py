"""Offline tests for the optional WebView2 build. No compiler or network needed."""

import hashlib
from importlib import util
from io import BytesIO
from pathlib import Path
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from tests.utils import REPO_ROOT, TempEnv


spec = util.spec_from_file_location("winpackage", REPO_ROOT / "packaging" / "windows.py")
win = util.module_from_spec(spec)
spec.loader.exec_module(win)


class WindowsPackageTest(unittest.TestCase):
    def setUp(self):
        self.home = self.enterContext(TempEnv()).home
        self.sdk = self.home / "sdk" / win.SDK_FILE
        source = BytesIO()
        with ZipFile(source, "w") as archive:
            for path in win.RUNTIME:
                archive.writestr(path, path.encode())
            archive.writestr("extras/developer.exe", b"not shipped")
            archive.writestr("../outside", b"not extracted")
        self.payload = source.getvalue()

    def test_fetch_requires_opt_in_and_checks_digest_before_caching(self):
        with patch.object(win, "urlopen", return_value=BytesIO(self.payload)) as fetch:
            with self.assertRaises(FileNotFoundError):
                win.sdk_bytes(self.sdk, False)
            fetch.assert_not_called()
            with self.assertRaisesRegex(ValueError, "digest"):
                win.sdk_bytes(self.sdk, True)
            fetch.assert_called_once_with(win.SDK_URL, timeout=60)
            self.assertFalse(self.sdk.exists())
        self.sdk.parent.mkdir()
        self.sdk.write_bytes(b"corrupt")
        with patch.object(win, "urlopen") as fetch, self.assertRaisesRegex(ValueError, "digest"):
            win.sdk_bytes(self.sdk, True)
        fetch.assert_not_called()
        self.assertEqual(self.sdk.read_bytes(), b"corrupt")

    def test_runtime_is_allowlisted_and_cached(self):
        target = self.home / "runtime"
        with (patch.object(win, "SDK_HASH", hashlib.sha256(self.payload).hexdigest()),
              patch.object(win, "urlopen", return_value=BytesIO(self.payload)) as fetch):
            win.runtime(self.sdk, target, download=True)
            self.assertEqual(win.sdk_bytes(self.sdk, True), self.payload)
            fetch.assert_called_once_with(win.SDK_URL, timeout=60)
            with self.assertRaises(FileExistsError):
                win.runtime(self.sdk, target)
        found = {p.relative_to(target).as_posix() for p in target.rglob("*") if p.is_file()}
        self.assertEqual(found, set(win.RUNTIME.values()))
        for source, dest in win.RUNTIME.items():
            self.assertEqual((target / dest).read_text(), source)
        self.assertFalse((target.parent / "outside").exists())
        for arch in ("x86", "x64", "arm64"):
            self.assertIn(f"runtimes/win-{arch}/native/WebView2Loader.dll", found)

    def test_command_builds_an_embedded_anycpu_application(self):
        folder = self.home / "with spaces"
        inputs = [Path("one.cs"), Path("two.cs")]
        exe = folder / win.EXE
        compiler = self.home / "Program Files" / "csc.exe"
        with patch.object(win, "compiler", return_value=compiler):
            args = win.compile_command(folder, inputs, exe)
        self.assertEqual(args[:6], [str(compiler), "/nologo", "/optimize+", "/target:winexe",
                                    "/platform:anycpu", "/codepage:65001"])
        self.assertEqual(args[-3:], [f"/out:{exe}", "one.cs", "two.cs"])
        self.assertIn(f"/resource:{folder / win.STUDIO},studio.html", args)
        self.assertIn(f"/resource:{REPO_ROOT / 'nyxuri/studio/apps.json'},apps.json", args)
        self.assertIn(f"/win32manifest:{REPO_ROOT / 'windows/app.manifest'}", args)
        for dll in (win.CORE, win.FORMS):
            self.assertIn(f"/reference:{folder / dll}", args)

    def test_archive_does_not_collect_browser_data_or_arbitrary_files(self):
        folder = self.home / win.FOLDER
        for name in (*win.PAYLOAD, "Nyxuri-Data/programs.json", "WebView2/Local State", "local.log"):
            p = folder / name
            p.parent.mkdir(exist_ok=True, parents=True)
            p.write_text(name, encoding="utf-8")
        target = self.home / win.ARCHIVE
        win.package(folder, target)
        with ZipFile(target) as archive:
            self.assertEqual(archive.namelist(), [f"{win.FOLDER}/{p}" for p in win.PAYLOAD])
            self.assertIsNone(archive.testzip())
        with self.assertRaises(FileExistsError):
            win.package(folder, target)

    def test_build_leaves_an_existing_delivery_untouched(self):
        marker = self.home / win.ARCHIVE
        marker.write_bytes(b"keep")
        with (patch.object(win, "compiler", return_value=Path("csc.exe")),
              patch.object(win.subprocess, "run") as run, self.assertRaises(FileExistsError)):
            win.build(self.home, self.sdk)
        run.assert_not_called()
        self.assertEqual(marker.read_bytes(), b"keep")
