"""Native protocol and registration checks. An offline Windows SDK cache is optional."""

import os
import subprocess
import unittest

from nyxuri.deploy import profiles
from tests.packaging.test_windows import win
from tests.utils import REPO_ROOT, TempEnv


@unittest.skipUnless(os.name == "nt" and win.SDK.is_file(), "Windows and cached WebView2 SDK required")
class CompanionTest(unittest.TestCase):
    def test_embedded_host_protocol_and_portable_apps(self):
        folder = self.enterContext(TempEnv()).home
        win.runtime(win.SDK, folder)
        profiles.write_studio(folder / win.STUDIO)
        test = REPO_ROOT / "tests/windows/CompanionTests.cs"
        inputs = [*sorted((REPO_ROOT / "windows").glob("*.cs")), test]
        probe = folder / "CompanionTests.exe"
        args = win.compile_command(folder, inputs, probe)
        args[args.index("/target:winexe")] = "/target:exe"
        args.append("/main:Nyxuri.Windows.CompanionTests")
        compiled = subprocess.run(args, cwd=folder, capture_output=True, timeout=60)
        self.assertEqual(compiled.args[0], str(win.compiler()))
        self.assertIn("/target:exe", compiled.args)
        self.assertEqual(compiled.args[-2:], [str(test), "/main:Nyxuri.Windows.CompanionTests"])
        self.assertEqual(compiled.returncode, 0, (compiled.stdout + compiled.stderr).decode(errors="replace"))
        result = subprocess.run([str(probe)], cwd=folder, capture_output=True, timeout=30)
        self.assertEqual(result.args, [str(probe)])
        self.assertEqual(result.returncode, 0, (result.stdout + result.stderr).decode(errors="replace"))
        self.assertRegex(result.stdout.decode("ascii").strip(), r"^COMPANION PASS [5-9][0-9]$")
