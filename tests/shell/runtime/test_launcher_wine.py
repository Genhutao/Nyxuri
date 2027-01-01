"""Isolated Wine review and launch contracts. Never execute a real EXE."""

from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
import json
import os
from pathlib import Path
import runpy
import shlex
import subprocess
import sys
import time
import unittest
from unittest.mock import patch

from tests.utils import SHELL_DIR, TempEnv


HELPER = SHELL_DIR / "scripts" / "system" / "launcher-wine.py"


def sample_exe() -> bytes:
    """Only the two signatures, PE offset and executable flag. No bytecode."""
    buf = bytearray(128)
    buf[:2] = b"MZ"
    buf[60] = 64
    buf[64:68] = b"PE\0\0"
    buf[86] = 2
    return bytes(buf)


class TestLauncherWine(unittest.TestCase):
    def setUp(self):
        self.home = self.enterContext(TempEnv()).home
        self.bin = self.home / "empty bin"
        self.bin.mkdir()
        self.runner = self.bin / ("wine.exe" if os.name == "nt" else "wine")
        self.runner.write_bytes(b"fake")
        self.runner.chmod(0o700)
        self.prefix = self.home / "QA Prefix"
        (self.prefix / "drive_c").mkdir(parents=True)
        (self.prefix / "system.reg").touch()
        self.file = self.home / "测试 it's a $(sample)&.ExE"
        self.file.write_bytes(sample_exe())
        self.path = str(self.file)
        self.enterContext(patch.dict(os.environ, {
            "USERPROFILE": str(self.home),
            "PATH": str(self.bin),
            "WINEPREFIX": str(self.prefix),
        }))
        os.environ.pop("NYXURI_WINE_RUNNER", None)
        self.helper = runpy.run_path(str(HELPER))
        self.request = self.helper["request"]

    def test_read_only_review_and_existing_system_handler_then_explicit_argv_launch(self):
        with patch("subprocess.Popen") as spawn:
            plan = self.request(["inspect", self.path])
            self.assertEqual(plan["status"], "ready")
            self.assertEqual(Path(plan["runner"]), self.runner)
            self.assertEqual(plan["prefix"], str(self.prefix))
            self.assertEqual(shlex.split(plan["command"]), [plan["runner"], self.path])
            stamp = plan["stamp"]
            self.assertRegex(stamp, r"^[a-f0-9]{64}$")
            self.assertEqual(self.request(["verify", self.path, stamp]), {"status": "verified"})
            spawn.assert_not_called()
            self.assertEqual(self.request(["launch", self.path, stamp]), {"status": "started"})
            spawn.assert_called_once_with(
                [plan["runner"], self.path], cwd=str(self.home), env=dict(os.environ),
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                close_fds=True, start_new_session=True,
            )

    def test_existing_default_prefix_and_wine64_fallback(self):
        self.prefix.rename(self.home / ".wine")
        del os.environ["WINEPREFIX"]
        os.environ["PATH"] += os.sep
        alternate = self.runner.with_name("wine64" + self.runner.suffix)
        self.runner.rename(alternate)
        with patch("subprocess.Popen") as spawn:
            plan = self.request(["inspect", self.path])
            self.assertEqual(plan["status"], "ready")
            self.assertEqual(Path(plan["runner"]), alternate)
            self.assertEqual(Path(plan["prefix"]), self.home / ".wine")
            spawn.assert_not_called()

    def test_loader_override_with_spaces_is_a_single_executable_and_never_falls_back(self):
        custom = self.home / ("My build " + self.runner.name)
        custom.write_bytes(b"fake")
        custom.chmod(0o700)
        with patch("subprocess.Popen") as spawn:
            for bad in ("", self.runner.name, str(self.bin), str(custom) + " --debug"):
                os.environ["NYXURI_WINE_RUNNER"] = bad
                plan = self.request(["inspect", self.path])
                self.assertEqual(plan["status"], "invalid-runner")
                self.assertEqual(self.request(["launch", self.path, plan["stamp"]]), {"status": "invalid-runner"})
            os.environ["NYXURI_WINE_RUNNER"] = str(custom)
            plan = self.request(["inspect", self.path])
            self.assertEqual(shlex.split(plan["command"]), [str(custom), self.path])
            del os.environ["NYXURI_WINE_RUNNER"]
            self.assertEqual(self.request(["launch", self.path, plan["stamp"]]), {"status": "changed"})
            spawn.assert_not_called()
            os.environ["NYXURI_WINE_RUNNER"] = str(custom)
            self.assertEqual(self.request(["launch", self.path, plan["stamp"]]), {"status": "started"})
            spawn.assert_called_once_with(
                [str(custom), self.path], cwd=str(self.home), env=dict(os.environ),
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                close_fds=True, start_new_session=True,
            )

    def test_prefix_header_is_bounded_and_matches_native_64_bit_images(self):
        registry = self.prefix / "system.reg"
        header = b"WINE REGISTRY Version 2\r\n;; All keys relative to MACHINE\r\n\r\n"
        with patch("subprocess.Popen") as spawn:
            for machine, label in ((0x014C, "x86"), (0xAA64, "ARM64"), (0x8664, "x64")):
                contents = bytearray(sample_exe())
                contents[68:70] = machine.to_bytes(2, "little")
                self.file.write_bytes(contents)
                registry.write_bytes(header + b"#arch=win32\r\n[Software]\r\n")
                plan = self.request(["inspect", self.path])
                self.assertEqual((plan["machine"], plan["prefixArch"]), (label, "win32"))
                self.assertEqual(plan["status"], "ready" if label == "x86" else "needs-win64")
                if label != "x86":
                    self.assertNotIn("command", plan)
                    self.assertEqual(self.request(["launch", self.path, plan["stamp"]]), {"status": "needs-win64"})
                    self.assertEqual(self.request(["verify", self.path, plan["stamp"]]), {"status": "verified"})
            registry.write_bytes(header + b"#arch=win64\n")
            ready = self.request(["inspect", self.path])
            self.assertEqual((ready["status"], ready["prefixArch"]), ("ready", "win64"))
            registry.write_bytes(header + b"#arch=win64\n[Edited]\n")
            self.assertEqual(self.request(["verify", self.path, ready["stamp"]]), {"status": "verified"})
            registry.write_bytes(header + b"#arch=win32\n")
            self.assertEqual(self.request(["launch", self.path, ready["stamp"]]), {"status": "changed"})
            for tail in (b"[Software]\n#arch=win32\n", b"\n" * 1024 + b"#arch=win32\n"):
                registry.write_bytes(header + tail)
                self.assertEqual(self.request(["inspect", self.path])["prefixArch"], "")
            spawn.assert_not_called()

    def test_recheck_drive_mapping_and_architecture_override(self):
        with patch("subprocess.Popen") as spawn:
            plan = self.request(["inspect", self.path])
            (self.prefix / "drive_c").rename(self.prefix / "old_drive")
            (self.prefix / "drive_c").mkdir()
            self.assertEqual(self.request(["launch", self.path, plan["stamp"]]), {"status": "changed"})
            plan = self.request(["inspect", self.path])
            os.environ["WINEARCH"] = "win32" if os.getenv("WINEARCH") != "win32" else "win64"
            self.assertEqual(self.request(["launch", self.path, plan["stamp"]]), {"status": "changed"})
            spawn.assert_not_called()

    def test_missing_or_relative_tools_and_prefix_do_not_bootstrap(self):
        missing = self.home / "new prefix"
        for paths, prefix, status in (
            (str(self.bin), str(missing), "missing-prefix"),
            (str(self.bin), ".", "missing-prefix"),
            (str(self.bin), "", "missing-prefix"),
            (str(self.home), str(self.prefix), "missing-wine"),
            (os.pathsep.join((".", "empty bin")), str(self.prefix), "missing-wine"),
        ):
            with self.subTest(paths=paths, prefix=prefix), patch("subprocess.Popen") as spawn:
                os.environ.update(PATH=paths, WINEPREFIX=prefix)
                plan = self.request(["inspect", self.path])
                self.assertEqual(plan["status"], status)
                self.assertNotIn("command", plan)
                self.assertEqual(self.request(["launch", self.path, plan["stamp"]]), {"status": status})
                self.assertEqual(self.request(["verify", self.path, plan["stamp"]]), {"status": "verified"})
                spawn.assert_not_called()
                self.assertFalse(missing.exists())

    def test_invalid_or_ambiguous_paths_and_non_programs_have_no_confirmation_stamp(self):
        folder = self.home / "Directory.exe"
        folder.mkdir()
        msi = self.file.with_suffix(".msi")
        msi.write_bytes(sample_exe())
        bidi = self.home / "reverse\u202egnp.exe"
        bidi.write_bytes(sample_exe())
        with patch("subprocess.Popen") as spawn:
            for name in ("", "--help", "file://" + self.path, "https://example.invalid/app.exe",
                         self.file.name, str(msi), str(folder), str(bidi), self.path + "\n.exe",
                         str(self.home / "missing.exe"), str(self.home / "missing" / ".." / self.file.name)):
                with self.subTest(path=name):
                    self.assertEqual(self.request(["inspect", name]), {"status": "invalid"})
            dll = bytearray(sample_exe())
            dll[87] = 0x20
            for data in (b"", b"MZ", b"MZ" + b"x" * 86, sample_exe()[:87], bytes(dll)):
                self.file.write_bytes(data)
                self.assertEqual(self.request(["inspect", self.path]), {"status": "invalid"})
            spawn.assert_not_called()

    @unittest.skipUnless(os.name == "posix", "POSIX links and FIFOs")
    def test_reject_link_pipe_and_backslash_before_launch(self):
        link = self.home / "redirect.exe"
        link.symlink_to(self.file)
        pipe = self.home / "pipe.exe"
        os.mkfifo(pipe)
        ambiguous = self.home / "other\\file.exe"
        ambiguous.write_bytes(sample_exe())
        for path in (link, pipe, ambiguous):
            self.assertEqual(self.request(["inspect", str(path)]), {"status": "invalid"})

    def test_recheck_identity_before_both_actions(self):
        with patch("subprocess.Popen") as spawn:
            for target in (self.file, self.runner):
                stamp = self.request(["inspect", self.path])["stamp"]
                replacement = self.home / "swap"
                replacement.write_bytes(target.read_bytes() + b"x")
                replacement.chmod(0o700)
                replacement.replace(target)
                for action in ("launch", "verify"):
                    self.assertEqual(self.request([action, self.path, stamp]), {"status": "changed"})
            stamp = self.request(["inspect", self.path])["stamp"]
            os.environ["WINEPREFIX"] = str(self.home)
            self.assertEqual(self.request(["launch", self.path, stamp]), {"status": "changed"})
            spawn.assert_not_called()

    def test_untrusted_verbs_stamps_and_extra_arguments_fail_closed(self):
        with patch("subprocess.Popen") as spawn:
            stamp = self.request(["inspect", self.path])["stamp"]
            for args in ([], ["launch", self.path], ["launch", self.path, ""],
                         ["launch", self.path, "wrong"], ["--execute", self.path, stamp],
                         ["launch", self.path, stamp, "/quiet"], ["inspect", self.path, "extra"]):
                self.assertIn(self.request(args)["status"], ("invalid", "changed"))
            spawn.assert_not_called()

    def test_process_creation_failure_returns_no_path_or_exception_details(self):
        stamp = self.request(["inspect", self.path])["stamp"]
        out, err = StringIO(), StringIO()
        with patch.object(sys, "argv", [str(HELPER), "launch", self.path, stamp]), \
                patch("subprocess.Popen", side_effect=PermissionError(self.path)), \
                redirect_stdout(out), redirect_stderr(err):
            self.helper["main"]()
        self.assertEqual(json.loads(out.getvalue()), {"status": "failed"})
        self.assertEqual(err.getvalue(), "")

    @unittest.skipUnless(os.name == "posix", "Linux argv hand-off to an inert test executable")
    def test_cli_passes_one_argument_to_only_the_fake_runner(self):
        marker = self.home / "marker"
        self.runner.write_text('#!/bin/sh\nprintf "%s\\n" "$#" "$1" "$WINEPREFIX" "$PWD" > "$MARKER"\n')
        env = {**os.environ, "MARKER": str(marker)}

        def cli(*args):
            argv = [sys.executable, "-I", str(HELPER), *args]
            with patch("subprocess.run", wraps=subprocess.run) as run:
                proc = subprocess.run(argv, env=env, text=True, capture_output=True, check=True, timeout=10)
            run.assert_called_once_with(argv, env=env, text=True, capture_output=True, check=True, timeout=10)
            self.assertEqual(proc.stderr, "")
            return json.loads(proc.stdout)

        plan = cli("inspect", self.path)
        self.assertEqual(plan["runner"], str(self.runner))
        self.assertEqual(cli("verify", self.path, plan["stamp"])["status"], "verified")
        self.assertFalse(marker.exists())
        self.assertEqual(cli("launch", self.path, plan["stamp"]), {"status": "started"})
        expected = ["1", self.path, str(self.prefix), str(self.home)]
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            if marker.is_file() and marker.read_text().splitlines() == expected:
                break
            time.sleep(0.01)
        self.assertEqual(marker.read_text().splitlines(), expected)
