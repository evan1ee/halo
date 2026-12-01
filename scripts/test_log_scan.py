#!/usr/bin/env python3
"""Unit tests for scripts/log-scan.py (M18-12)."""
from __future__ import annotations

import importlib.util
import subprocess
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
SCRIPT = HERE / "log-scan.py"
FIXTURES = HERE / "fixtures" / "log"

spec = importlib.util.spec_from_file_location("log_scan", SCRIPT)
log_scan = importlib.util.module_from_spec(spec)
sys.modules["log_scan"] = log_scan
spec.loader.exec_module(log_scan)


class LogScanTests(unittest.TestCase):
    def findings(self, name: str, plain: list[str] | None = None) -> list:
        lines = (FIXTURES / name).read_text().splitlines()
        return log_scan.scan(lines, plain or [], "one.mbm.halo")

    def test_clean_log_has_no_findings(self) -> None:
        self.assertEqual(self.findings("clean.log", plain=["hello secret sentinel"]), [])

    def test_every_leak_class_is_found_on_its_line(self) -> None:
        found = {(f.line_no, f.rule) for f in self.findings("leaky.log", plain=["hello secret sentinel"]) if f.halo}
        for expected in [(3, "matrix-user-id"), (4, "matrix-room-id"), (5, "matrix-event-id"), (6, "mxc-url"),
                         (7, "access-token"), (8, "access-token"), (9, "push-token"), (11, "recovery-key"),
                         (12, "known-plaintext")]:
            self.assertIn(expected, found)

    def test_hashed_ids_and_last_four_push_token_are_fine(self) -> None:
        lines = {f.line_no for f in self.findings("leaky.log")}
        self.assertFalse(lines & {1, 2, 10, 14}, lines)

    def test_sdk_lines_are_reported_separately(self) -> None:
        sdk = [f for f in self.findings("leaky.log") if not f.halo]
        self.assertEqual([(f.line_no, f.rule) for f in sdk], [(13, "matrix-user-id")])

    def test_excerpt_never_contains_the_secret(self) -> None:
        for f in self.findings("leaky.log", plain=["hello secret sentinel"]):
            for secret in ("alice", "AbCdEfGhIjKl", "syt_YWxpY2U", "abcdefghijklmnopqrstuvwxyz", "hello secret sentinel"):
                self.assertNotIn(secret, f.excerpt)

    def test_ignore_regex_skips_harness_lines(self) -> None:
        lines = (FIXTURES / "leaky.log").read_text().splitlines()
        kept = log_scan.scan(lines, [], "one.mbm.halo", ignore=["LEAK"])
        self.assertEqual([f.line_no for f in kept], [13])

    def run_cli(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run([sys.executable, str(SCRIPT), *args], capture_output=True, text=True, check=False)

    def test_exit_codes(self) -> None:
        self.assertEqual(self.run_cli(str(FIXTURES / "clean.log")).returncode, 0)
        self.assertEqual(self.run_cli(str(FIXTURES / "leaky.log")).returncode, 1)


if __name__ == "__main__":
    unittest.main()
