#!/usr/bin/env python3
"""Unit tests for scripts/public-test.sh: it refuses to start without the settings, and never prints their values."""
from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "public-test.sh"
SECRET = "do-not-print-this-value"


def run(env_file: Path | str, extra: dict[str, str] | None = None) -> subprocess.CompletedProcess[str]:
    env = {"PATH": os.environ["PATH"], "HOME": os.environ.get("HOME", "/"), "HALO_CONTRACT_ENV": str(env_file)}
    env.update(extra or {})
    return subprocess.run(["bash", str(SCRIPT)], capture_output=True, text=True, env=env, timeout=30)


class PublicTestScript(unittest.TestCase):
    def test_missing_env_file_exits_2(self) -> None:
        result = run("/nonexistent/contract.env")
        self.assertEqual(result.returncode, 2)
        self.assertIn("not found", result.stderr)

    def test_missing_public_variables_exit_2_and_are_named_without_values(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            env_file = Path(directory) / "contract.env"
            env_file.write_text(
                f"TEST_RUNNER_HALO_PUBLIC_SERVER=https://example.org\nTEST_RUNNER_HALO_PUBLIC_USER=alice\n"
                f"TEST_RUNNER_HALO_PUBLIC_PASSWORD={SECRET}\n"
            )
            result = run(env_file)
        self.assertEqual(result.returncode, 2)
        self.assertIn("TEST_RUNNER_HALO_PUBLIC_PEER_USER", result.stderr)
        self.assertIn("TEST_RUNNER_HALO_PUBLIC_PEER_PASSWORD", result.stderr)
        self.assertNotIn(SECRET, result.stdout + result.stderr)
        self.assertNotIn("alice", result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
