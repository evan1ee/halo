#!/usr/bin/env python3
"""Budgets of the scale gate (ARCHITECTURE_AUDIT §6 item 12, D139): judges one `scale-measure.py` result per account.

The limits are the NFRs of TEST_STRATEGY §7 (NFR-12 memory, NFR-14 sync at scale, the 1 s idle CPU of message search). The
numbers come from a simulator on the dev Mac: they show the amount of work and trends, so the gate stops a release candidate that
got clearly worse; the iPhone numbers stay with `scripts/perf.py --device`.
"""
from __future__ import annotations

# key in the result, label, limit, unit. A missing key is a failure: a step that didn't run hasn't passed.
BUDGETS = [
    ("firstListSeconds", "first sync → all rooms in the list (NFR-14)", 60.0, "s"),
    ("catchUpSeconds", "catch-up after a day (NFR-14)", 10.0, "s"),
    ("idleCPUSecondsPerMinute", "CPU per idle minute (MESSAGE_SEARCH §4)", 1.0, "s"),
    ("settledMB", "memory settled (NFR-12)", 200.0, "MB"),
    ("firstPeakMB", "peak memory, first sync (NFR-12)", 300.0, "MB"),
    ("catchUpPeakMB", "peak memory, catch-up (NFR-12)", 300.0, "MB"),
]

# Accounts whose rooms the budgets are written for; the two-room `scalebig` account is judged by `perf.py` (long history).
GATED_ACCOUNTS = ("scale300", "scale1000")


def judge(result: dict) -> list[str]:
    """Every budget `result` misses, as one line each; empty when it passes."""
    failures = []
    for key, label, limit, unit in BUDGETS:
        value = result.get(key)
        if not isinstance(value, (int, float)):
            failures.append(f"{label}: not measured")
        elif value > limit:
            failures.append(f"{label}: {value:.1f} {unit} > {limit:g} {unit}")
    return failures


def judge_all(results: list[dict]) -> list[str]:
    """Failures of every gated account in `results`, each line starting with the account."""
    lines = []
    for result in results:
        account = result.get("account", "?")
        if account in GATED_ACCOUNTS:
            lines += [f"{account}: {failure}" for failure in judge(result)]
    return lines
