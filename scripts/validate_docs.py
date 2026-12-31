#!/usr/bin/env python3
"""Validate the Halo documentation tree.

Checks: required files, feature-spec and ADR sections, relative links, that every
referenced ID (Dnn, ADR-nnnn, F-*, V-*, Q-*, AC-*, S-scenarios) is defined where it must be,
that every [DECISION] label carries a D/ADR id, and that "AGENTS.md §N" references exist.
Exit code 0 = all checks passed, 1 = failures (printed).
"""
from __future__ import annotations

import hashlib
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"

REQUIRED = [
    "AGENTS.md", "README.md", "LICENSE", ".gitignore", "ios/SDKVERSION.md",
    "docs/security/inventory/rust-deps-matrix-sdk-ffi.csv",
]

# Feature specs: each required section is matched by a regex on "## " headings.
FEATURE_SECTIONS = {
    "purpose": r"purpose",
    "user stories": r"user stories",
    "functional requirements": r"functional requirements",
    "non-functional requirements": r"non-functional",
    "user flows": r"flows?",
    "state transitions": r"state",
    "data models": r"data models?",
    "API boundaries": r"api boundar",
    "error scenarios": r"error",
    "edge cases": r"edge cases",
    "acceptance criteria": r"acceptance criteria",
    "test requirements": r"test requirements",
}
ADR_SECTIONS = ["Context", "Problem", "Considered alternatives", "Decision", "Rationale",
                "Trade-offs", "Consequences"]
MIN_ADRS = 14

failures: list[str] = []


def fail(msg: str) -> None:
    failures.append(msg)


def md_files() -> list[pathlib.Path]:
    files = [p for p in DOCS.rglob("*.md")]
    files += [ROOT / n for n in ("AGENTS.md", "README.md", "CONTRIBUTING.md", "CLAUDE.md", "HANDOFF.md", "SECURITY.md", "ios/SDKVERSION.md")]
    infra_dir = ROOT / "infra"
    if infra_dir.exists():
        files += [p for p in infra_dir.rglob("*.md")]
    return sorted({f for f in files if f.exists()})


def text_without_code(text: str) -> str:
    return re.sub(r"```.*?```", "", text, flags=re.S)


def check_required() -> None:
    for rel in REQUIRED:
        if not (ROOT / rel).exists():
            fail(f"missing required file: {rel}")


def check_feature_specs() -> None:
    feat_dir = DOCS / "features"
    if not feat_dir.exists():
        return
    for spec in sorted(feat_dir.glob("*.md")):
        if spec.name.startswith("_"):
            continue
        headings = [h.lower() for h in re.findall(r"^## (.+)$", spec.read_text(), flags=re.M)]
        for name, pattern in FEATURE_SECTIONS.items():
            if not any(re.search(pattern, h) for h in headings):
                fail(f"{spec.relative_to(ROOT)}: missing section '{name}'")


def check_adrs() -> None:
    adr_dir = DOCS / "adr"
    if not adr_dir.exists():
        return
    adrs = sorted(p for p in adr_dir.glob("[0-9][0-9][0-9][0-9]-*.md"))
    if not adrs:
        return
    if len(adrs) < MIN_ADRS:
        fail(f"expected at least {MIN_ADRS} ADRs, found {len(adrs)}")
    index_path = adr_dir / "README.md"
    index = index_path.read_text() if index_path.exists() else ""
    for adr in adrs:
        body = adr.read_text()
        for section in ADR_SECTIONS:
            if not re.search(rf"^## {re.escape(section)}\b", body, flags=re.M):
                fail(f"{adr.relative_to(ROOT)}: missing section '{section}'")
        if "**Status:**" not in body:
            fail(f"{adr.relative_to(ROOT)}: missing Status")
        if index_path.exists() and adr.name not in index:
            fail(f"docs/adr/README.md: ADR {adr.name} not indexed")


LINK_RE = re.compile(r"\[[^\]]*\]\(([^)\s]+)\)")
MD_LINK_FULL_RE = re.compile(r"\[[^\]]*\]\([^)]+\)")
URL_RE = re.compile(r"https?://\S+")
GIT_HISTORY_REF_RE = re.compile(r"\b[0-9a-f]{7,40}:[^\s`'\"),;]+")
GIT_HISTORY_CMD_RE = re.compile(r"\bgit\s+(?:show|diff|log)\b")
PLAIN_DOC_REF_RE = re.compile(r"(?<![A-Za-z0-9_/:.-])((?:\.\./|\./|[A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+\.md)\b")


def check_links() -> None:
    for f in md_files():
        for target in LINK_RE.findall(text_without_code(f.read_text())):
            if re.match(r"^[a-z]+:", target) or target.startswith("#"):
                continue
            path = target.split("#", 1)[0]
            if not path:
                continue
            if not (f.parent / path).resolve().exists():
                fail(f"{f.relative_to(ROOT)}: broken link -> {target}")


def find_dangling_plain_text_doc_refs(file_path: pathlib.Path, text: str, root: pathlib.Path = ROOT) -> list[str]:
    """Detect dangling plain-text `.md` references while ignoring code fences, URLs, markdown links, and Git-history refs."""
    problems: list[str] = []
    in_fence = False
    try:
        rel = file_path.relative_to(root)
    except ValueError:
        rel = file_path
    for line_no, raw_line in enumerate(text.splitlines(), start=1):
        stripped = raw_line.strip()
        if stripped.startswith("```"):
            in_fence = not in_fence
            continue
        if in_fence or GIT_HISTORY_CMD_RE.search(raw_line):
            continue
        cleaned = URL_RE.sub("", raw_line)
        cleaned = MD_LINK_FULL_RE.sub("", cleaned)
        cleaned = GIT_HISTORY_REF_RE.sub("", cleaned)
        for m in PLAIN_DOC_REF_RE.finditer(cleaned):
            ref = m.group(1)
            if (file_path.parent / ref).resolve().exists() or (root / ref).resolve().exists():
                continue
            problems.append(f"{rel}:{line_no}: dangling document reference -> {ref}")
    return problems


def check_plain_text_doc_refs() -> None:
    for f in md_files():
        for problem in find_dangling_plain_text_doc_refs(f, f.read_text(), ROOT):
            fail(problem)


def collect(pattern: str, files: list[pathlib.Path]) -> set[str]:
    found: set[str] = set()
    for f in files:
        found.update(re.findall(pattern, f.read_text()))
    return found


def check_ids() -> None:
    files = md_files()
    if (DOCS / "DECISION_LOG.md").exists():
        decision_log = (DOCS / "DECISION_LOG.md").read_text()
        defined_d = set(re.findall(r"^\| (D\d+) \|", decision_log, flags=re.M))
        for d in sorted(collect(r"\bD\d{1,2}\b", files)):
            if d not in defined_d:
                fail(f"decision {d} referenced but not defined in DECISION_LOG.md")

    if (DOCS / "adr").exists():
        adr_numbers = {p.name[:4] for p in (DOCS / "adr").glob("[0-9][0-9][0-9][0-9]-*.md")}
        if adr_numbers:
            for a in sorted(collect(r"\bADR-(\d{4})\b", files)):
                if a not in adr_numbers and a != "NNNN":
                    fail(f"ADR-{a} referenced but no file docs/adr/{a}-*.md")

    if (DOCS / "SOURCES.md").exists():
        sources = (DOCS / "SOURCES.md").read_text()
        defined_f = set(re.findall(r"^- (F-[A-Z]+-\d+)\b", sources, flags=re.M))
        for fid in sorted(collect(r"\bF-(?:LIC|FFI|SDK|SPEC|BOT|PUSH|SYN|CI)-\d+\b", files)):
            if fid not in defined_f:
                fail(f"fact {fid} referenced but not defined in SOURCES.md")

    if (DOCS / "OPEN_QUESTIONS.md").exists():
        open_q = (DOCS / "OPEN_QUESTIONS.md").read_text()
        defined_vq = set(re.findall(r"^\| ((?:V|Q)-[A-Z0-9-]+) \|", open_q, flags=re.M))
        family = {re.sub(r"-\d+$", "", x) for x in defined_vq}
        for vq in sorted(collect(r"\b(?:V|Q)-[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*\b", files)):
            if vq not in defined_vq and vq not in family:
                fail(f"item {vq} referenced but not defined in OPEN_QUESTIONS.md")

    # An acceptance criterion is *defined* only by a list item that starts with its ID.
    if (DOCS / "REQUIREMENTS.md").exists():
        requirements = (DOCS / "REQUIREMENTS.md").read_text()
        ac_def = re.compile(r"^- (?:\*\*)?(AC-[A-Z]+-?\d+)(?:\*\*)?\s", flags=re.M)
        defined_ac = set(ac_def.findall(requirements))
        if (DOCS / "features").exists():
            for f in (DOCS / "features").glob("*.md"):
                defined_ac.update(ac_def.findall(f.read_text()))
        for ac in sorted(collect(r"\bAC-[A-Z]+-?\d+\b", files)):
            if ac not in defined_ac:
                fail(f"acceptance criterion {ac} referenced but never defined")


def check_scenarios() -> None:
    u_path = DOCS / "testing" / "UNREAD_REGRESSION_TESTS.md"
    i_path = DOCS / "testing" / "INTEGRATION_TESTS.md"
    if not (u_path.exists() and i_path.exists()):
        return
    files = md_files()
    catalogue = u_path.read_text() + i_path.read_text()
    scenario_re = r"\b(S\d{2}[a-z]?|S-[A-Z0-9]+-\d+)\b"
    defined = set(re.findall(scenario_re, catalogue))
    for sid in sorted(collect(scenario_re, files)):
        if sid not in defined:
            fail(f"scenario {sid} referenced but not in the testing catalogues")


def check_labels_and_stale() -> None:
    stale = ["docs/decisions.md", "01-PRD.md", "02-Technical-Architecture.md", "03-Licensing",
             "05-Unread-Notification-Design.md"]
    for f in md_files():
        body = f.read_text()
        for s in stale:
            if s in body:
                fail(f"{f.relative_to(ROOT)}: reference to removed document '{s}'")
        if body.count("```") % 2:
            fail(f"{f.relative_to(ROOT)}: unbalanced code fences")
        for label in re.findall(r"\*\*\[([A-Z]+)", body):
            if label not in {"VERIFIED", "DECISION", "ASSUMPTION", "OPEN"}:
                fail(f"{f.relative_to(ROOT)}: unknown statement label [{label}]")


DECISION_LABEL_RE = re.compile(r"\*\*\[DECISION[^\]]*\]")  # labels are bold; prose mentions are not
LABEL_DEFINITION_ROW = "| **[DECISION]** |"  # the label's own definition in docs/README.md


def check_decision_labels() -> None:
    """Every [DECISION ...] label must name the decision it records (docs/README.md, AGENTS.md §15)."""
    for f in md_files():
        for line_no, line in enumerate(f.read_text().splitlines(), start=1):
            if line.startswith(LABEL_DEFINITION_ROW):
                continue
            for label in DECISION_LABEL_RE.findall(line):
                if not re.search(r"\bD\d+\b|\bADR-\d{4}\b", label):
                    fail(f"{f.relative_to(ROOT)}:{line_no}: {label.lstrip('*')} has no D/ADR id")


def check_agents_sections() -> None:
    """References like "AGENTS.md §12" must point at an existing "## 12." heading."""
    agents = (ROOT / "AGENTS.md").read_text()
    sections = set(re.findall(r"^## (\d+)\.", agents, flags=re.M))
    ref_re = re.compile(r"AGENTS\.md\)?\s*§\s*(\d+)((?:\s*(?:,|and)\s*§\s*\d+)*)")
    for f in md_files():
        for m in ref_re.finditer(f.read_text()):
            for num in [m.group(1)] + re.findall(r"\d+", m.group(2)):
                if num not in sections:
                    fail(f"{f.relative_to(ROOT)}: reference to missing AGENTS.md §{num}")


def check_roadmap_budget() -> None:
    """docs/ROADMAP.md stays short enough to read whole (AGENTS.md §18, doc_budgets.py)."""
    if not (DOCS / "ROADMAP.md").exists():
        return
    sys.path.insert(0, str(ROOT / "scripts"))
    sys.dont_write_bytecode = True
    import doc_budgets
    for problem in doc_budgets.roadmap((DOCS / "ROADMAP.md").read_text()):
        fail(problem)


def validate_sdkversion_metadata(root: pathlib.Path = ROOT) -> list[str]:
    """Deterministically verify ios/SDKVERSION.md patch files, SHA-256, and pin parity with scripts/allowed-deps.json."""
    sdk_file = root / "ios" / "SDKVERSION.md"
    if not sdk_file.exists():
        return []
    problems: list[str] = []
    meta: dict[str, str] = {}
    for line in sdk_file.read_text().splitlines():
        if ":" in line and not line.startswith("#") and not line.startswith(" "):
            key, _, val = line.partition(":")
            if re.fullmatch(r"[a-z0-9_]+", key.strip()):
                meta[key.strip()] = val.strip()
    for key in ("sdk_patch", "sdk_crypto_patch", "sdk_request_patch"):
        patch_rel = meta.get(key)
        patch_sha = meta.get(f"{key}_sha256")
        if not patch_rel:
            continue
        patch_path = root / patch_rel
        if not patch_path.exists():
            problems.append(f"ios/SDKVERSION.md: {key} file not found -> {patch_rel}")
        elif patch_sha:
            actual = hashlib.sha256(patch_path.read_bytes()).hexdigest()
            if actual != patch_sha:
                problems.append(
                    f"ios/SDKVERSION.md: {key}_sha256 mismatch for {patch_rel} (doc={patch_sha}, actual={actual})"
                )
    pkg_version = meta.get("package_version")
    allowed_path = root / "scripts" / "allowed-deps.json"
    if pkg_version and allowed_path.exists():
        data = json.loads(allowed_path.read_text())
        for url, spec in data.get("swift_packages", {}).items():
            if "matrix-rust-components-swift" in url:
                allowed_exact = spec.get("exact")
                if allowed_exact and allowed_exact != pkg_version:
                    problems.append(
                        f"ios/SDKVERSION.md: package_version ({pkg_version}) != scripts/allowed-deps.json ({allowed_exact})"
                    )
    return problems


def check_sdkversion_metadata() -> None:
    for problem in validate_sdkversion_metadata(ROOT):
        fail(problem)


def check_agents_budget() -> None:
    """Root AGENTS.md stays within its byte budget (doc_budgets.py)."""
    agents_path = ROOT / "AGENTS.md"
    if not agents_path.exists():
        return
    sys.path.insert(0, str(ROOT / "scripts"))
    sys.dont_write_bytecode = True
    import doc_budgets
    for problem in doc_budgets.agents(agents_path.read_text()):
        fail(problem)


def main() -> int:
    check_required()
    check_feature_specs()
    check_adrs()
    check_links()
    check_plain_text_doc_refs()
    check_ids()
    check_scenarios()
    check_labels_and_stale()
    check_decision_labels()
    check_agents_sections()
    check_roadmap_budget()
    check_agents_budget()
    check_sdkversion_metadata()
    if failures:
        print(f"validate-docs: {len(failures)} problem(s)")
        for msg in failures:
            print(f"  - {msg}")
        return 1
    print("validate-docs: all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
