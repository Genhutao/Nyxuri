
from __future__ import annotations

import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
SCRIPTS = REPO / "shell" / "scripts" / "dev"


class DevToolingPathTest(unittest.TestCase):
    def test_compile_shaders_targets_plugins_and_committed_qsbs(self):
        script = (SCRIPTS / "compile-shaders.sh").read_text(encoding="utf-8")
        self.assertIn(
            'find "${project_dir}/plugins" "${project_dir}/services" "${project_dir}/ui"',
            script,
        )
        self.assertIn('output_dir="$source_dir/../qsb"', script)
        self.assertIn('--qsbversion 64', script)
        self.assertNotIn("project_dir}/units", script)
        for stage in ("frag", "vert"):
            pattern = f"shaders/{stage}/*.{stage}"
            self.assertIn(f"-path '*/{pattern}'", script)
            sources = sorted((REPO / "shell").rglob(pattern))
            self.assertIn(REPO / "shell/ui" / f"shaders/{stage}/spatial_sweep.{stage}", sources)
            for source in sources:
                qsb = source.parents[1] / "qsb" / (source.name + ".qsb")
                self.assertTrue(qsb.is_file(), f"missing committed qsb for {source.relative_to(REPO)}")
                self.assertGreater(qsb.stat().st_size, 0)

    def test_no_retired_units_path_in_scripts_or_hooks(self):
        candidates = [
            path for path in SCRIPTS.rglob("*")
            if path.is_file() and "__pycache__" not in path.parts
        ] + list((REPO / "plugins").glob("*/hooks/*"))
        for path in candidates:
            if not path.is_file():
                continue
            text = path.read_text(encoding="utf-8", errors="ignore")
            self.assertNotIn("units/", text, f"{path.relative_to(REPO)} still points at retired units/")


if __name__ == "__main__":
    unittest.main()
