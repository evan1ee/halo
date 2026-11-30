#!/usr/bin/env python3
"""Tests for scale_budgets.py: the gate passes the measured baseline and fails each budget it misses."""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import scale_budgets as budgets  # noqa: E402

# 1,000 rooms, message search as shipped (TEST_STRATEGY §7, 2026-11-25).
BASELINE = {"account": "scale1000", "firstListSeconds": 18.9, "catchUpSeconds": 1.6, "idleCPUSecondsPerMinute": 0.75,
            "settledMB": 182, "firstPeakMB": 133, "catchUpPeakMB": 195}


class ScaleBudgetTests(unittest.TestCase):
    def test_baseline_passes(self):
        self.assertEqual(budgets.judge(BASELINE), [])
        self.assertEqual(budgets.judge_all([BASELINE]), [])

    def test_each_budget_fails_alone(self):
        for key, _, limit, _ in budgets.BUDGETS:
            result = dict(BASELINE, **{key: limit * 1.5})
            failures = budgets.judge(result)
            self.assertEqual(len(failures), 1, key)

    def test_value_at_the_limit_passes(self):
        result = dict(BASELINE, catchUpSeconds=10.0)
        self.assertEqual(budgets.judge(result), [])

    def test_missing_measurement_fails(self):
        result = dict(BASELINE)
        del result["catchUpSeconds"]
        self.assertEqual(budgets.judge(result), ["catch-up after a day (NFR-14): not measured"])

    def test_only_gated_accounts_are_judged(self):
        big = {"account": "scalebig", "firstListSeconds": 2.0}
        self.assertEqual(budgets.judge_all([big]), [])
        slow = dict(BASELINE, firstListSeconds=75.0)
        self.assertEqual(budgets.judge_all([slow, big]),
                         ["scale1000: first sync → all rooms in the list (NFR-14): 75.0 s > 60 s"])


if __name__ == "__main__":
    unittest.main()
