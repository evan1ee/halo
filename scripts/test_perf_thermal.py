#!/usr/bin/env python3
"""Unit tests for the thermal-state report of scripts/perf.py."""
from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location("perf", Path(__file__).resolve().parent / "perf.py")
perf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(perf)


class Thermal(unittest.TestCase):
    def test_reads_lines_in_order(self) -> None:
        lines = ["noise", "halo-perf-thermal test1Launch start nominal", "x halo-perf-thermal test1Launch end fair",
                 "halo-perf-thermal test2RoomOpen start fair"]
        self.assertEqual(perf.read_thermal(lines), {"test1Launch": ["nominal", "fair"], "test2RoomOpen": ["fair"]})

    def test_hottest(self) -> None:
        self.assertEqual(perf.hottest(["nominal", "serious", "fair"]), "serious")
        self.assertIsNone(perf.hottest(["unknown"]))

    def test_report_flags_a_hot_run(self) -> None:
        line, hot = perf.thermal_report({"test1Launch": ["fair", "serious"]})
        self.assertTrue(hot)
        self.assertIn("test1Launch fair→serious", line)
        self.assertIn("hot", line)

    def test_report_warm_and_cool(self) -> None:
        self.assertEqual(perf.thermal_report({"t": ["nominal", "fair"]})[1], False)
        self.assertIn("warm", perf.thermal_report({"t": ["nominal", "fair"]})[0])
        self.assertNotIn("warm", perf.thermal_report({"t": ["nominal"]})[0])
        self.assertEqual(perf.thermal_report({}), ("Thermal state: not recorded.", False))


if __name__ == "__main__":
    unittest.main()
