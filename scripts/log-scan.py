#!/usr/bin/env python3
"""Scans an exported unified-log text for things SECURITY §6 says must never be logged (M18-12).

Usage:
  scripts/log-scan.py LOGFILE [--plain TEXT ...] [--ignore REGEX ...] [--include-sdk] [--halo-subsystem one.mbm.halo]

Capture a session with, for example:
  xcrun simctl spawn <udid> log show --style compact --info --debug --start "<time>" \\
      --predicate 'subsystem BEGINSWITH "one.mbm.halo"' > session.log
(drop the predicate to include the SDK's and the system's lines; they are then reported separately).

Looks for: full Matrix IDs (user @a:b, room !a:b, alias #a:b, event $id), mxc:// URLs, access/refresh tokens and
`Authorization: Bearer`, Synapse/MAS token prefixes, recovery keys and passphrases, push tokens longer than four
characters, and any plain text given with --plain (for example the message a UI test sent).

Exit status 1 when a line of Halo's own subsystem matches. Lines from other subsystems (the Rust SDK, the system) are
listed under "SDK / other" and only fail the run with --include-sdk. Findings print the line number, the rule and a
redacted excerpt: the matched secret itself is never echoed.
"""
from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass

HOST = r"[A-Za-z0-9][A-Za-z0-9.\-]*(?::\d{1,5})?"
RULES: list[tuple[str, re.Pattern[str]]] = [
    ("matrix-user-id", re.compile(rf"@[A-Za-z0-9._=/+\-]+:{HOST}")),
    ("matrix-room-id", re.compile(rf"![A-Za-z0-9._=/+\-]{{6,}}:{HOST}")),
    ("matrix-room-alias", re.compile(rf"#[A-Za-z0-9._=/+\-]+:[A-Za-z0-9][A-Za-z0-9\-]*\.[A-Za-z0-9.\-]+")),
    ("matrix-event-id", re.compile(r"(?<![\w$])\$[A-Za-z0-9_+/\-]{20,}={0,2}(?![\w])")),
    ("matrix-event-id", re.compile(rf"(?<![\w$])\$[A-Za-z0-9_+/.\-]{{6,}}:{HOST}")),
    ("mxc-url", re.compile(r"mxc://\S+")),
    ("access-token", re.compile(r"\b(?:syt|mct|mat|mar|sdt|syr)_[A-Za-z0-9_\-]{8,}")),
    ("access-token", re.compile(r"(?i)\b(?:access|refresh)[_ -]?token\b\s*[:=\"']+\s*\S{6,}")),
    ("access-token", re.compile(r"(?i)\bbearer\s+[A-Za-z0-9._~+/\-]{12,}")),
    ("access-token", re.compile(r"(?i)\baccess_token\b")),
    ("recovery-key", re.compile(r"\b(?:[A-Za-z0-9]{4}[ -]){11}[A-Za-z0-9]{4}\b")),
    ("recovery-key", re.compile(r"(?i)\b(?:recovery[ _-]?key|passphrase|passcode|password|secret)\b\s*[:=]\s*[^\s,;]{4,}")),
    ("push-token", re.compile(r"(?i)\b(?:push|device|apns)[_ -]?token\b\s*[:=]?\s*[\"']?[0-9A-Za-z]{5,}")),
    ("push-token", re.compile(r"\b[0-9a-fA-F]{64}\b")),
]
# An explicit "<redacted>"/"-"/length-only value is fine: e.g. `push-token=…abcd` (last four) or `token=<private>`.
SAFE_VALUE = re.compile(r"(?i)(?:<private>|<redacted>|\bnone\b|\bnil\b|\*{3,}|…[0-9A-Za-z]{1,4}\b|\.\.\.[0-9A-Za-z]{1,4}\b)")


@dataclass(frozen=True)
class Finding:
    line_no: int
    rule: str
    halo: bool
    excerpt: str


def redact(line: str, span: tuple[int, int]) -> str:
    start, end = span
    shown = line[max(0, start - 30):start] + f"<{end - start} chars>" + line[end:end + 10]
    return re.sub(r"\s+", " ", shown).strip()


def scan(lines: list[str], plain: list[str], halo_subsystem: str, ignore: list[str] | None = None) -> list[Finding]:
    findings: list[Finding] = []
    needles = [p.lower() for p in plain if p]
    skip = [re.compile(r) for r in ignore or []]
    for n, line in enumerate(lines, 1):
        if any(r.search(line) for r in skip):
            continue
        halo = f"[{halo_subsystem}" in line
        seen: set[tuple[str, int]] = set()
        for rule, pattern in RULES:
            for m in pattern.finditer(line):
                if rule in ("push-token", "recovery-key") and SAFE_VALUE.search(m.group(0)):
                    continue
                if (rule, m.start()) in seen:
                    continue
                seen.add((rule, m.start()))
                findings.append(Finding(n, rule, halo, redact(line, m.span())))
        lowered = line.lower()
        for needle in needles:
            at = lowered.find(needle)
            if at >= 0:
                findings.append(Finding(n, "known-plaintext", halo, redact(line, (at, at + len(needle)))))
    return findings


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("logfile")
    ap.add_argument("--plain", action="append", default=[], help="text that must not appear (repeatable)")
    ap.add_argument("--ignore", action="append", default=[], metavar="REGEX",
                    help="skip lines matching this regex, e.g. XCUITest's accessibility dumps (repeatable)")
    ap.add_argument("--include-sdk", action="store_true", help="fail on SDK / other-subsystem findings too")
    ap.add_argument("--halo-subsystem", default="one.mbm.halo")
    args = ap.parse_args(argv[1:])
    with open(args.logfile, encoding="utf-8", errors="replace") as f:
        lines = f.read().splitlines()
    findings = scan(lines, args.plain, args.halo_subsystem, args.ignore)
    halo_lines = sum(1 for line in lines if f"[{args.halo_subsystem}" in line)
    print(f"log-scan: {len(lines)} lines, {halo_lines} from {args.halo_subsystem}")
    for title, mine in (("Halo", True), ("SDK / other", False)):
        group = [f for f in findings if f.halo == mine]
        print(f"{title}: {len(group)} finding(s)")
        for f in group:
            print(f"  line {f.line_no}: {f.rule}: ...{f.excerpt}")
    failing = [f for f in findings if f.halo or args.include_sdk]
    if failing:
        print(f"log-scan: FAILED ({len(failing)} finding(s))")
        return 1
    print("log-scan: ok")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
