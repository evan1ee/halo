#!/usr/bin/env python3
"""Self-test for the sensitive-logging SwiftLint rules (SECURITY §6, M18-12).

Runs `.swiftlint.yml` over scripts/fixtures/lint: Bad.swift must trip every rule on the right lines, Good.swift none.
Skipped when swiftlint isn't installed.
"""
import json
import os
import pathlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIX = os.path.join(ROOT, "scripts", "fixtures", "lint")


def lint(name):
    """Lint one fixture with the repo config minus its `included`/`excluded` path filters."""
    with tempfile.TemporaryDirectory() as tmp:
        shutil.copy(os.path.join(FIX, name), tmp)
        out, skip = [], False
        for line in pathlib.Path(ROOT, ".swiftlint.yml").read_text().split("\n"):
            if line.startswith(("included:", "excluded:")):
                skip = True
                continue
            if skip and line.startswith(("  ", "#")):
                continue
            skip = False
            out.append(line)
        conf = os.path.join(tmp, "cfg.yml")
        with open(conf, "w") as f:
            f.write("\n".join(out))
        r = subprocess.run(["swiftlint", "lint", "--no-cache", "--quiet", "--reporter", "json", "--config", conf,
                            os.path.join(tmp, name)], capture_output=True, text=True, cwd=tmp)
        return json.loads(r.stdout or "[]")


@unittest.skipUnless(shutil.which("swiftlint"), "swiftlint not installed")
class SensitiveLoggingRules(unittest.TestCase):
    def test_bad_fixture_trips_every_rule_on_the_right_lines(self):
        hits = sorted((v["line"], v["rule_id"]) for v in lint("Bad.swift"))
        self.assertEqual(hits, [
            (2, "no_combine"),
            (5, "no_print"), (6, "no_print"), (7, "no_print"),
            (8, "logger_interpolation_needs_privacy"), (9, "logger_interpolation_needs_privacy"),
            (10, "logger_interpolation_needs_privacy"), (11, "logger_interpolation_needs_privacy"),
            (12, "no_dispatch_semaphore"),
        ])

    def test_good_fixture_is_clean(self):
        self.assertEqual(lint("Good.swift"), [])


if __name__ == "__main__":
    unittest.main()
