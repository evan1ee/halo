#!/usr/bin/env python3
"""Checks the pinned dependencies against public GitHub security advisories (SECURITY §8/§9, M18-12).

Usage: advisory_check.py [--offline-json FILE] [--repo-root DIR]

Pinned versions come from the repository itself: ios/SDKVERSION.md (matrix-rust-components-swift), the Rust crate list
docs/security/inventory/rust-deps-matrix-sdk-ffi.csv (every crate linked into the SDK framework) and the GRDB pin in
ios/Packages/HaloApple/Package.swift. Two public-data queries, no user data and no token beyond the caller's own `gh`
login (used only for rate limits):
  1. GitHub Advisory Database (`gh api /advisories?ecosystem=rust|swift&affects=pkg@ver,…`), then each result is
     re-checked locally against the pinned version, so a loosely matching server answer is not reported.
  2. Each upstream repository's own published advisories (`/repos/{owner}/{repo}/security-advisories`), matched by the
     affected crate/package name and version range.
An advisory listed in docs/security/advisory-ignore.txt (`GHSA-… reason`) is reported as ignored with its reason.

Exit status: 0 nothing affects a pinned version; 1 at least one advisory does; 2 the check could not run (no `gh`,
no network). A skipped check is not a passed check.
"""
from __future__ import annotations

import argparse
import csv
import json
import re
import subprocess
import sys
from pathlib import Path

REPOS = ["matrix-org/matrix-rust-sdk", "matrix-org/vodozemac", "element-hq/matrix-rust-components-swift",
         "groue/GRDB.swift", "ruma/ruma"]


def parse_version(text: str) -> tuple[int, ...]:
    nums = re.findall(r"\d+", text.split("-")[0].split("+")[0])
    return tuple(int(n) for n in nums) or (0,)


def _cmp(a: tuple[int, ...], b: tuple[int, ...]) -> int:
    n = max(len(a), len(b))
    a, b = a + (0,) * (n - len(a)), b + (0,) * (n - len(b))
    return (a > b) - (a < b)


def in_range(version: str, range_text: str | None) -> bool:
    """True when `version` satisfies a GitHub `vulnerable_version_range` such as ">= 0.8.0, < 0.11.1"."""
    if not range_text or not range_text.strip():
        return True  # no range given: every version is affected
    v = parse_version(version)
    for clause in range_text.split(","):
        m = re.match(r"\s*(>=|<=|>|<|=)?\s*([0-9][^\s]*)\s*$", clause)
        if not m:
            return True  # unparseable: be conservative and treat as affected
        op, bound = m.group(1) or "=", parse_version(m.group(2))
        c = _cmp(v, bound)
        if not {">=": c >= 0, "<=": c <= 0, ">": c > 0, "<": c < 0, "=": c == 0}[op]:
            return False
    return True


def load_pins(root: Path) -> dict[str, dict[str, list[str]]]:
    """ecosystem -> package -> pinned versions (a crate can be linked in more than one version)."""
    pins: dict[str, dict[str, list[str]]] = {"rust": {}, "swift": {}}
    with (root / "docs/security/inventory/rust-deps-matrix-sdk-ffi.csv").open() as f:
        for row in csv.DictReader(f):
            pins["rust"].setdefault(row["crate"], []).append(row["version"])
    sdk = (root / "ios/SDKVERSION.md").read_text()
    # Halo's own build (D152) records the Element release it corresponds to; advisories are about that one.
    m = re.search(r"^base_package_version:\s*(\S+)", sdk, re.M) or re.search(r"^package_version:\s*(\S+)", sdk, re.M)
    if m:
        pins["swift"]["matrix-rust-components-swift"] = [m.group(1)]
    pkg = (root / "ios/Packages/HaloApple/Package.swift").read_text()
    m = re.search(r'groue/GRDB\.swift"?,\s*exact:\s*"([^"]+)"', pkg)
    if m:
        pins["swift"]["GRDB.swift"] = [m.group(1)]
    return pins


def load_ignores(root: Path) -> dict[str, str]:
    path = root / "docs/security/advisory-ignore.txt"
    out: dict[str, str] = {}
    if path.exists():
        for line in path.read_text().splitlines():
            line = line.strip()
            if line and not line.startswith("#"):
                ghsa, _, reason = line.partition(" ")
                out[ghsa] = reason.strip() or "(no reason given)"
    return out


def gh(path: str) -> list[dict]:
    r = subprocess.run(["gh", "api", "--paginate", "-H", "Accept: application/vnd.github+json", path],
                       capture_output=True, text=True, check=False)
    if r.returncode != 0:
        raise RuntimeError(f"gh api {path.split('?')[0]} failed: {r.stderr.strip()[:200]}")
    text = r.stdout.strip()
    if not text:
        return []
    # --paginate prints one JSON array per page, back to back.
    items: list[dict] = []
    decoder = json.JSONDecoder()
    pos = 0
    while pos < len(text):
        value, end = decoder.raw_decode(text, pos)
        items += value if isinstance(value, list) else [value]
        pos = end
        while pos < len(text) and text[pos].isspace():
            pos += 1
    return items


def affecting(advisories: list[dict], pins: dict[str, dict[str, list[str]]]) -> dict[str, dict]:
    """Advisories whose affected package and range match a pinned version."""
    hits: dict[str, dict] = {}
    known = {name.lower(): versions for eco in pins.values() for name, versions in eco.items()}
    for adv in advisories:
        if adv.get("withdrawn_at"):
            continue
        for vuln in adv.get("vulnerabilities") or []:
            pkg = ((vuln.get("package") or {}).get("name") or "").lower()
            pkg_key = pkg.rsplit("/", 1)[-1]
            if pkg_key not in known:
                continue
            for version in known[pkg_key]:
                if not in_range(version, vuln.get("vulnerable_version_range")):
                    continue
                ghsa = adv.get("ghsa_id") or adv.get("id") or "?"
                hits[f"{ghsa}:{pkg_key}:{version}"] = {
                    "ghsa": ghsa, "cve": adv.get("cve_id"), "severity": adv.get("severity"),
                    "summary": adv.get("summary"), "package": pkg_key, "pinned": version,
                    "range": vuln.get("vulnerable_version_range"),
                    "fixed": vuln.get("patched_versions") or vuln.get("first_patched_version"),
                }
    return hits


def query_database(pins: dict[str, dict[str, list[str]]]) -> tuple[list[dict], int]:
    found: list[dict] = []
    queries = 0
    for eco, mapping in pins.items():
        names = [f"{n}@{v}" for n, versions in mapping.items() for v in versions]
        for i in range(0, len(names), 100):
            chunk = names[i:i + 100]
            found += gh(f"/advisories?ecosystem={eco}&per_page=100&affects={','.join(chunk)}")
            queries += 1
    return found, queries


def query_repos() -> tuple[list[dict], int]:
    found: list[dict] = []
    for repo in REPOS:
        found += gh(f"/repos/{repo}/security-advisories?per_page=100&state=published")
    return found, len(REPOS)


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--repo-root", default=str(Path(__file__).resolve().parent.parent))
    ap.add_argument("--offline-json", help="advisories JSON (a list) to evaluate instead of querying GitHub (tests)")
    args = ap.parse_args(argv[1:])
    root = Path(args.repo_root)
    pins = load_pins(root)
    ignores = load_ignores(root)
    print(f"advisory-check: {sum(map(len, pins['rust'].values()))} crate versions in the SDK framework, "
          f"matrix-rust-components-swift {pins['swift'].get('matrix-rust-components-swift')}, GRDB {pins['swift'].get('GRDB.swift')}")
    try:
        if args.offline_json:
            advisories, n = json.loads(Path(args.offline_json).read_text()), 0
        else:
            db, n1 = query_database(pins)
            repo, n2 = query_repos()
            advisories, n = db + repo, n1 + n2
    except (RuntimeError, FileNotFoundError) as e:
        print(f"advisory-check: COULD NOT RUN: {e}", file=sys.stderr)
        return 2
    hits = affecting(advisories, pins)
    print(f"advisory-check: {n} queries, {len(advisories)} advisories returned, {len(hits)} apply to a pinned version")
    failing = 0
    for h in sorted(hits.values(), key=lambda h: h["ghsa"]):
        ignored = ignores.get(h["ghsa"])
        tag = f"IGNORED ({ignored})" if ignored else "AFFECTED"
        failing += 0 if ignored else 1
        print(f"  {tag}: {h['ghsa']} {h['cve'] or ''} [{h['severity']}] {h['package']} {h['pinned']} "
              f"(vulnerable {h['range']}, fixed {h['fixed']}): {h['summary']}")
    if failing:
        print(f"advisory-check: FAILED ({failing} advisory/advisories affect a pinned version)")
        return 1
    print("advisory-check: ok (no advisory affects a pinned version)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
