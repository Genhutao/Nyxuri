"""Compile the native backend and run isolated C# contracts, never real applications."""

import os
from pathlib import Path
import subprocess
import unittest

from tests.utils import REPO_ROOT, TempEnv


@unittest.skipUnless(os.name == "nt", "Requires Windows Shell and .NET Framework")
class WindowsBackendTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.home = cls.enterClassContext(TempEnv()).home
        root = Path(os.environ["SystemRoot"]) / "Microsoft.NET"
        compiler = next(
            (root / arch / "v4.0.30319/csc.exe" for arch in ("Framework64", "Framework")
             if (root / arch / "v4.0.30319/csc.exe").is_file()), None,
        )
        if compiler is None:
            raise AssertionError("Windows .NET Framework compiler missing")
        cls.compiler = compiler
        cls.test_exe = cls.home / "BackendTests.exe"
        sources = [
            "windows/BackendNative.cs", "windows/BackendPackageTable.cs",
            "windows/Programs.cs", "windows/Packages.cs", "tests/windows/BackendTests.cs",
        ]
        command = [
            str(compiler), "/nologo", "/target:exe", "/langversion:5", "/warnaserror+",
            "/codepage:65001", "/r:System.Drawing.dll", "/r:System.Web.Extensions.dll", "/out:" + str(cls.test_exe),
            *(str(REPO_ROOT / file) for file in sources),
        ]
        result = subprocess.run(command, cwd=cls.home, capture_output=True, timeout=90)
        if result.args != command or result.returncode or not cls.test_exe.is_file():
            raise AssertionError(result.stdout + result.stderr)

    def run_case(self, case):
        result = subprocess.run(
            [str(self.test_exe), case], cwd=self.home, timeout=90, capture_output=True,
            text=True, encoding="utf-8", errors="replace",
        )
        self.assertEqual(result.args, [str(self.test_exe), case])
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stdout.strip(), "PASS " + case)

    def test_discovered_shortcuts_store_aliases_icons_and_stale_launches(self):
        self.run_case("programs")

    def test_shell_execute_launches_only_the_isolated_windowless_fixture(self):
        fixture = self.home / "Fixture Files" / "Windowless Probe.exe"
        fixture.parent.mkdir()
        command = [
            str(self.compiler), "/nologo", "/target:winexe", "/langversion:5", "/warnaserror+",
            "/codepage:65001", "/out:" + str(fixture),
            str(REPO_ROOT / "tests/windows/BackendLaunchProbe.cs"),
        ]
        compiled = subprocess.run(command, cwd=self.home, capture_output=True, timeout=90)
        self.assertEqual(compiled.args, command)
        self.assertEqual(compiled.returncode, 0, compiled.stdout + compiled.stderr)
        self.run_case("shell-execute")

    def test_snapshot_limits_and_concurrent_icon_cache(self):
        self.run_case("bounds")

    def test_language_aware_exact_id_matching_and_unknown_states(self):
        self.run_case("table")

    def test_trusted_catalog_only_and_fixed_interactive_command_shape(self):
        self.run_case("packages")

    def test_search_accepts_only_complete_unambiguous_package_rows(self):
        self.run_case("search-table")

    def test_search_term_and_single_use_install_capabilities(self):
        self.run_case("search")

    def test_bounded_query_output_timeout_and_failure_handling(self):
        self.run_case("query")
