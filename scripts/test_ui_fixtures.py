#!/usr/bin/env python3
"""Unit tests for scripts/ui-fixtures.py: missing settings exit 2 and are named without values; only missing rooms are planned."""
from __future__ import annotations

import importlib.util
import os
import subprocess
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "ui-fixtures.py"
spec = importlib.util.spec_from_file_location("ui_fixtures", SCRIPT)
ui_fixtures = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ui_fixtures)


class UIFixtures(unittest.TestCase):
    def test_missing_settings_exit_2_without_values(self) -> None:
        env = {"PATH": os.environ["PATH"], "TEST_RUNNER_HALO_UI_TEST_USER": "secret-user"}
        result = subprocess.run(["python3", str(SCRIPT), "prepare"], capture_output=True, text=True, env=env, timeout=30)
        self.assertEqual(result.returncode, 2)
        self.assertIn("TEST_RUNNER_HALO_UI_TEST_PASSWORD", result.stderr)
        self.assertNotIn("secret-user", result.stdout + result.stderr)

    def test_plan_skips_rooms_that_exist(self) -> None:
        planned = ui_fixtures.plan({"Keyboard short chat": "!a:x", "Low priority fixture chat": "!b:x"})
        self.assertEqual([name for name, _ in planned], ["Keyboard long room", "Link preview fixture chat"])
        self.assertEqual(len(ui_fixtures.plan({})), len(ui_fixtures.ROOMS))


if __name__ == "__main__":
    unittest.main()
