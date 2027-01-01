"""Real Qt pointer, keyboard and 2D/3D reversals on shared M3 controls."""
import os
from pathlib import Path
import subprocess
import unittest

from tests.shell.ui.test_m3e_controls import QML_RUNNER, _build_import_tree
from tests.utils import TempEnv


@unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
class ControlProjection(unittest.TestCase):
    def _check_projection(self, backend):
        with TempEnv() as env:
            _build_import_tree(env.home)
            probe = Path(__file__).with_name("ControlProjectionProbe.qml")
            cmd = [str(QML_RUNNER), "-I", str(env.home), str(probe)]
            result = subprocess.run(
                cmd, cwd=env.home, timeout=20, capture_output=True, text=True, encoding="utf-8",
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": backend,
                     "QT_ASSUME_STDERR_HAS_CONSOLE": "1", "QSG_FIXED_ANIMATION_STEP": "1",
                     "QSG_RHI_BACKEND": "null", "QSG_RENDER_LOOP": "basic", "QSG_RHI_DISABLE_DISK_CACHE": "1"},
            )
            self.assertEqual(result.args, cmd)
        output = result.stdout + result.stderr
        # Only the final step returns the backend-specific completion code.
        self.assertEqual(result.returncode, {"software": 80, "rhi": 81}[backend], output)
        for warning in ("TypeError", "ReferenceError", "Binding loop", "Cannot assign", "Unable to assign",
                        "invalid context", "Error:", "is not a function"):
            self.assertNotIn(warning, output)

    def test_pointer_projection_and_cleanup(self):
        self._check_projection("software")

    def test_cached_shadow_tracks_projection(self):
        # The null RHI instantiates the real shadow without a GPU. This checks
        # its offsets, cache and lifetime, not the driver's pixel output.
        self._check_projection("rhi")
