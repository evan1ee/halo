#!/usr/bin/env python3
"""Size budgets for HANDOFF.md and docs/ROADMAP.md (AGENTS.md §18 "Keeping HANDOFF and ROADMAP small").

Both files are read at the start of every session, so they stay short enough to read whole: status, what is open and
links. Build detail lives in git log, the specs, DECISION_LOG and docs/development/ROADMAP_NOTES.md. Pure functions over
the text, used by check_handoff.py (HANDOFF) and validate_docs.py (ROADMAP); tests in test_doc_budgets.py.
"""
from __future__ import annotations

import re

HANDOFF_MAX_LINES = 150
HANDOFF_MAX_BYTES = 12_000
HANDOFF_MAX_LINE_CHARS = 250
HANDOFF_MAX_PROMPT_LINES = 30
HANDOFF_MAX_SESSIONS = 3          # top-level bullets in "## 2. Completed work"

ROADMAP_MAX_BYTES = 48_000
ROADMAP_MAX_ROW_CHARS = 560       # one task row of a §3 table
ROADMAP_MAX_NOTE_CHARS = 200      # the italic status note of a task row: status and what is open, nothing else
AGENTS_MAX_BYTES = 3_000          # root AGENTS.md stays concise (irreducible domain invariants only; rest lives in lints/tests)

TASK_ROW = re.compile(r"^\| \[[x ]\] \*\*(M\d+-\d+)")
ITALIC = re.compile(r"(?<![*\w])\*(?!\*)([^*]+?)\*(?![*\w])")


def _section(text: str, heading: str) -> str:
    match = re.search(rf"^## {re.escape(heading)}.*?$(.*?)(?=^## |\Z)", text, flags=re.M | re.S)
    return match.group(1) if match else ""


def handoff(text: str, name: str = "HANDOFF.md") -> list[str]:
    problems = []
    lines = text.splitlines()
    if len(lines) > HANDOFF_MAX_LINES:
        problems.append(f"{name}: {len(lines)} lines, over {HANDOFF_MAX_LINES}: move history to git log, link to docs")
    size = len(text.encode())
    if size > HANDOFF_MAX_BYTES:
        problems.append(f"{name}: {size:,} bytes, over {HANDOFF_MAX_BYTES:,}: summarise and link instead of copying")
    outside_prompt = text.split("## 7. Next Session Prompt", 1)[0].splitlines()
    for number, line in enumerate(outside_prompt, start=1):
        if len(line) > HANDOFF_MAX_LINE_CHARS:
            problems.append(f"{name}:{number}: line of {len(line)} characters, over {HANDOFF_MAX_LINE_CHARS}: "
                            "split it into nested bullets")
    sessions = re.findall(r"^- ", _section(text, "2. Completed work"), flags=re.M)
    if len(sessions) > HANDOFF_MAX_SESSIONS:
        problems.append(f"{name}: {len(sessions)} sessions in §2, over {HANDOFF_MAX_SESSIONS}: older ones live in git log")
    block = re.search(r"```text\n(.*?)\n```", text.split("## 7. Next Session Prompt", 1)[-1], flags=re.S)
    if block and len(block.group(1).splitlines()) > HANDOFF_MAX_PROMPT_LINES:
        problems.append(f"{name}: Next Session Prompt over {HANDOFF_MAX_PROMPT_LINES} lines: point to sections instead")
    return problems


def roadmap(text: str, name: str = "docs/ROADMAP.md") -> list[str]:
    problems = []
    size = len(text.encode())
    if size > ROADMAP_MAX_BYTES:
        problems.append(f"{name}: {size:,} bytes, over {ROADMAP_MAX_BYTES:,}: move build notes to "
                        "development/ROADMAP_NOTES.md, collapse finished milestones into §11")
    for line in text.splitlines():
        row = TASK_ROW.match(line)
        if not row:
            continue
        task = row.group(1)
        if len(line) > ROADMAP_MAX_ROW_CHARS:
            problems.append(f"{name}: {task} row has {len(line)} characters, over {ROADMAP_MAX_ROW_CHARS}")
        longest = max((len(note) for note in ITALIC.findall(line)), default=0)
        if longest > ROADMAP_MAX_NOTE_CHARS:
            problems.append(f"{name}: {task} status note has {longest} characters, over {ROADMAP_MAX_NOTE_CHARS}: "
                            f"keep status and what is open, move the rest to ROADMAP_NOTES.md#{task.lower()}")
    return problems


def agents(text: str, name: str = "AGENTS.md") -> list[str]:
    size = len(text.encode())
    if size > AGENTS_MAX_BYTES:
        return [f"{name}: {size:,} bytes, over {AGENTS_MAX_BYTES:,}: enforce rules in scripts/check_boundaries.py or .swiftlint.yml instead of prose"]
    return []
