#!/usr/bin/env python3
"""Tests for doc_budgets.py: the size budgets of HANDOFF.md and ROADMAP.md (AGENTS.md §18)."""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import doc_budgets as budgets  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent


def handoff_text(sessions: int = 3, prompt_lines: int = 5, extra: str = "") -> str:
    done = "\n".join(f"- session {n}" for n in range(sessions))
    prompt = "\n".join(f"line {n}" for n in range(prompt_lines))
    return (f"# Handoff\n\nLast updated: 2026-12-04\n\n## 1. Current status\n- ok\n{extra}\n"
            f"## 2. Completed work (last 3 sessions)\n{done}\n  - nested detail\n\n## 3. Key decisions\n- D1\n\n"
            f"## 7. Next Session Prompt\n```text\n{prompt}\n```\n")


def task_row(note: str, task: str = "M26-7", tail: str = "") -> str:
    return f"| [ ] **{task} Task** (*{note}*): what{tail} | R · M | done when |"


class HandoffBudgetTests(unittest.TestCase):
    def test_small_handoff_passes(self):
        self.assertEqual(budgets.handoff(handoff_text()), [])

    def test_too_many_lines_fail(self):
        text = handoff_text(extra="\n".join("- x" for _ in range(budgets.HANDOFF_MAX_LINES)))
        self.assertTrue(any("lines, over" in p for p in budgets.handoff(text)))

    def test_too_many_bytes_fail(self):
        filler = "\n".join("- " + "y" * 200 for _ in range(budgets.HANDOFF_MAX_BYTES // 200 + 1))
        self.assertTrue(any("bytes, over" in p for p in budgets.handoff(handoff_text(extra=filler))))

    def test_long_line_fails_but_not_in_the_prompt(self):
        long = "- " + "z" * budgets.HANDOFF_MAX_LINE_CHARS
        self.assertTrue(any("characters, over" in p for p in budgets.handoff(handoff_text(extra=long))))
        text = handoff_text().replace("line 0", "z" * 400)
        self.assertEqual(budgets.handoff(text), [])

    def test_a_fourth_session_fails_nested_bullets_do_not(self):
        self.assertEqual(budgets.handoff(handoff_text(sessions=3)), [])
        self.assertTrue(any("sessions in §2" in p for p in budgets.handoff(handoff_text(sessions=4))))

    def test_long_prompt_fails(self):
        text = handoff_text(prompt_lines=budgets.HANDOFF_MAX_PROMPT_LINES + 1)
        self.assertTrue(any("Next Session Prompt" in p for p in budgets.handoff(text)))


class RoadmapBudgetTests(unittest.TestCase):
    def test_short_row_passes(self):
        self.assertEqual(budgets.roadmap(task_row("built 2026-12-04; open: a device 📱")), [])

    def test_long_status_note_fails_and_names_the_archive(self):
        problems = budgets.roadmap(task_row("x" * (budgets.ROADMAP_MAX_NOTE_CHARS + 1)))
        self.assertEqual(len(problems), 1)
        self.assertIn("ROADMAP_NOTES.md#m26-7", problems[0])

    def test_note_at_the_limit_passes(self):
        self.assertEqual(budgets.roadmap(task_row("x" * budgets.ROADMAP_MAX_NOTE_CHARS)), [])

    def test_long_row_fails(self):
        row = task_row("short", tail=" w" * budgets.ROADMAP_MAX_ROW_CHARS)
        self.assertTrue(any("row has" in p for p in budgets.roadmap(row)))

    def test_bold_is_not_a_note(self):
        self.assertEqual(budgets.roadmap(f"| [x] **M1-1 {'b' * 300}** (*short*): x | R | y |"), [])

    def test_too_many_bytes_fail(self):
        text = "\n".join("plain line " + "p" * 80 for _ in range(budgets.ROADMAP_MAX_BYTES // 80))
        self.assertTrue(any("bytes, over" in p for p in budgets.roadmap(text)))


class RepositoryTests(unittest.TestCase):
    def test_agents_budget_rejects_bloat(self):
        self.assertEqual(budgets.agents("# AGENTS.md\n"), [])
        self.assertTrue(any("bytes, over" in p for p in budgets.agents("x" * (budgets.AGENTS_MAX_BYTES + 1))))

    def test_the_repository_files_are_within_budget(self):
        self.assertEqual(budgets.agents((ROOT / "AGENTS.md").read_text()), [])
        if (ROOT / "HANDOFF.md").exists():
            self.assertEqual(budgets.handoff((ROOT / "HANDOFF.md").read_text()), [])
        if (ROOT / "docs" / "ROADMAP.md").exists():
            self.assertEqual(budgets.roadmap((ROOT / "docs" / "ROADMAP.md").read_text()), [])


if __name__ == "__main__":
    unittest.main()
