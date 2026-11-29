"""Runtime UI checks: loads qml/Main.qml in a real Qt Quick engine.

Uses tools/preview (Lomiri stand-ins + a local fake Open-Meteo server) and
needs PyQt5 with QtQuick, the Qt Quick Controls 2 / LocalStorage QML modules,
and xvfb-run. Skipped when those are missing. Set PYTHON to the interpreter
that has PyQt5 if it is not `python3`.
"""
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PREVIEW = ROOT / "tools" / "preview" / "preview.sh"
PY = os.environ.get("PYTHON", "python3")


def runtime_available():
    if not shutil.which("xvfb-run"):
        return False
    try:
        subprocess.run([PY, "-c", "from PyQt5 import QtQuick"], check=True,
                       capture_output=True, timeout=60)
        return True
    except Exception:
        return False


@unittest.skipUnless(runtime_available(), "PyQt5 / xvfb-run not available")
class RuntimeUiTests(unittest.TestCase):
    def run_preview(self, *scenarios, size=None):
        out = tempfile.mkdtemp(prefix="dw-ui-")
        env = dict(os.environ, PYTHON=PY)
        if size:
            env.update(HARNESS_SIZE=size, QT_SCALE_FACTOR="1")
        proc = subprocess.run([str(PREVIEW), str(ROOT), out, *scenarios],
                              capture_output=True, text=True, timeout=400, env=env)
        return proc, out

    def test_behaviour_checks_pass(self):
        proc, _ = self.run_preview("checks")
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertNotIn("CHECK FAILED", proc.stdout)

    def test_convergence_layout_and_keyboard(self):
        # Monitor-sized window: sidebar, capped width, shortcuts by real key presses.
        proc, _ = self.run_preview("wide-checks", size="1920x1050")
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertNotIn("CHECK FAILED", proc.stdout)

    def test_wide_screens_load_without_qml_warnings(self):
        proc, _ = self.run_preview("main", "cities", "search", "remove", size="1280x800")
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

    def test_every_screen_loads_without_qml_warnings(self):
        scenarios = ["main", "scrolled", "night", "storm", "snow", "cities",
                     "search", "remove", "error", "loading", "restart-saved"]
        proc, out = self.run_preview(*scenarios)
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        # restart-saved also checks that pages do not stack (1.1.2 fix)
        self.assertNotIn("CHECK FAILED", proc.stdout)
        for sc in scenarios:
            self.assertTrue((Path(out) / (sc + ".png")).stat().st_size > 10000, sc)


if __name__ == "__main__":
    unittest.main(verbosity=2)
