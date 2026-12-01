#!/usr/bin/env python3
"""Unit tests for scripts/advisory_check.py (offline: advisories come from a JSON file, M18-12)."""
from __future__ import annotations

import importlib.util
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "advisory_check.py"
spec = importlib.util.spec_from_file_location("advisory_check", SCRIPT)
mod = importlib.util.module_from_spec(spec)
sys.modules["advisory_check"] = mod
spec.loader.exec_module(mod)


def adv(ghsa: str, pkg: str, rng: str, fixed: str = "9.9.9") -> dict:
    return {"ghsa_id": ghsa, "cve_id": None, "severity": "high", "summary": "s",
            "vulnerabilities": [{"package": {"name": pkg}, "vulnerable_version_range": rng, "patched_versions": fixed}]}


class RangeTests(unittest.TestCase):
    def test_ranges(self) -> None:
        self.assertTrue(mod.in_range("0.10.0", ">= 0.8.0, < 0.11.1"))
        self.assertFalse(mod.in_range("0.11.1", ">= 0.8.0, < 0.11.1"))
        self.assertFalse(mod.in_range("0.19.1", "< 0.19.0"))
        self.assertTrue(mod.in_range("0.7.0", "0.7.0"))
        self.assertTrue(mod.in_range("1.2.3", None))
        self.assertTrue(mod.in_range("0.103.16", "<= 0.103.16"))
        self.assertFalse(mod.in_range("0.103.16", "> 0.103.16"))
        self.assertTrue(mod.in_range("1.0", "< 1.0.1"))


class CliTests(unittest.TestCase):
    def run_with(self, advisories: list[dict], ignore: str | None = None) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "docs/security/inventory").mkdir(parents=True)
            (root / "ios/Packages/HaloApple").mkdir(parents=True)
            (root / "docs/security/inventory/rust-deps-matrix-sdk-ffi.csv").write_text(
                "crate,version,license,repository,only_with_sentry_feature\n"
                "matrix-sdk-crypto,0.19.1,Apache-2.0,x,no\nrustls,0.23.46,MIT,x,no\nrustls,0.22.0,MIT,x,no\n")
            (root / "ios/SDKVERSION.md").write_text("package_version: 26.11.17\n")
            (root / "ios/Packages/HaloApple/Package.swift").write_text(
                '.package(url: "https://github.com/groue/GRDB.swift", exact: "7.12.0"),\n')
            if ignore:
                (root / "docs/security/advisory-ignore.txt").write_text(ignore)
            feed = root / "feed.json"
            feed.write_text(json.dumps(advisories))
            return subprocess.run([sys.executable, str(SCRIPT), "--repo-root", str(root), "--offline-json", str(feed)],
                                  capture_output=True, text=True, check=False)

    def test_fixed_version_passes(self) -> None:
        r = self.run_with([adv("GHSA-aaaa", "matrix-sdk-crypto", "< 0.19.0")])
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_affected_version_fails_and_is_named(self) -> None:
        r = self.run_with([adv("GHSA-bbbb", "matrix-sdk-crypto", ">= 0.12.0, < 0.20.0")])
        self.assertEqual(r.returncode, 1)
        self.assertIn("GHSA-bbbb", r.stdout)

    def test_second_pinned_version_of_a_crate_is_checked(self) -> None:
        r = self.run_with([adv("GHSA-cccc", "rustls", "< 0.23.0")])
        self.assertEqual(r.returncode, 1)
        self.assertIn("0.22.0", r.stdout)

    def test_ignore_file_downgrades_with_reason(self) -> None:
        r = self.run_with([adv("GHSA-dddd", "rustls", "< 0.23.0")], ignore="GHSA-dddd not reachable: client only\n")
        self.assertEqual(r.returncode, 0)
        self.assertIn("IGNORED (not reachable: client only)", r.stdout)

    def test_withdrawn_and_unrelated_packages_are_skipped(self) -> None:
        withdrawn = adv("GHSA-eeee", "rustls", "< 1.0.0")
        withdrawn["withdrawn_at"] = "2026-01-01"
        r = self.run_with([withdrawn, adv("GHSA-ffff", "unrelated", "< 9.0.0")])
        self.assertEqual(r.returncode, 0)


if __name__ == "__main__":
    unittest.main()
