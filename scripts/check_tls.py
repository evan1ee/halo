#!/usr/bin/env python3
"""Fails when something weakens TLS verification (SECURITY §5, AGENTS.md §14/§17, M18-12).

Usage: check_tls.py [repo-root]

1. Shipping Info.plists (the App Info.plist used by Beta/Release, and the extensions') must not set
   NSAllowsArbitraryLoads, NSAllowsArbitraryLoadsInWebContent, NSAllowsArbitraryLoadsForMedia,
   NSAllowsLocalNetworking, or NSExceptionAllowsInsecureHTTPLoads (any NSExceptionDomains entry) to true.
2. The Debug-only Info-Debug.plist may set only NSAllowsLocalNetworking (plain http to the dev server), and
   project.yml must use it for the Debug configuration only.
3. Production Swift (everything under ios/ except Tests/UITests) must not handle URL authentication
   challenges (which could accept `serverTrust` unconditionally), build a trust credential, call the SDK's
   `disable_ssl_verification`, or set a TLS minimum below 1.2. A reviewed exception ends its line with
   `// tls-reviewed: <reason>`.
"""
from __future__ import annotations

import plistlib
import re
import sys
from pathlib import Path

ATS_FLAGS = ("NSAllowsArbitraryLoads", "NSAllowsArbitraryLoadsInWebContent", "NSAllowsArbitraryLoadsForMedia",
             "NSAllowsLocalNetworking")
SHIPPING_PLISTS = ("ios/App/Support/Info.plist", "ios/NotificationService/Info.plist",
                   "ios/ShareExtension/Info.plist", "ios/WidgetExtension/Info.plist")
DEBUG_PLIST = "ios/App/Support/Info-Debug.plist"

SWIFT_PATTERNS = [
    (re.compile(r"didReceive\s+challenge|URLAuthenticationChallenge"),
     "handles URL authentication challenges (could accept serverTrust unconditionally)"),
    (re.compile(r"URLCredential\s*\(\s*trust\s*:|\.serverTrust\b|SecTrustSetExceptions|SecTrustSetAnchorCertificates"),
     "builds or alters a server-trust credential"),
    (re.compile(r"(?i)disable_?ssl_?verification"), "disables SSL verification"),
    (re.compile(r"(?i)tls(?:Minimum|Maximum)SupportedProtocolVersion\s*=\s*\.?(?:TLSv1[01]?\b|tlsProtocol1[01]?\b|SSLv)"),
     "sets a TLS protocol version below 1.2"),
    (re.compile(r"\.(?:tlsProtocol1[01]?|SSLProtocol[23]|sslProtocol[23]|tls10|tls11)\b"),
     "uses a TLS/SSL protocol version below 1.2"),
]


def _plist(path: Path) -> dict:
    with path.open("rb") as f:
        return plistlib.load(f)


def ats_problems(plist: dict, allow: tuple[str, ...]) -> list[str]:
    ats = plist.get("NSAppTransportSecurity") or {}
    out = [f"{k} = true" for k in ATS_FLAGS if ats.get(k) is True and k not in allow]
    for domain, cfg in (ats.get("NSExceptionDomains") or {}).items():
        if isinstance(cfg, dict) and cfg.get("NSExceptionAllowsInsecureHTTPLoads") is True:
            out.append(f"NSExceptionDomains[{domain}].NSExceptionAllowsInsecureHTTPLoads = true")
    return out


def check_project_yml(text: str) -> list[str]:
    """Info-Debug.plist is allowed for the Debug configuration only."""
    problems: list[str] = []
    config = None
    for line in text.splitlines():
        m = re.match(r"^\s+(Debug|Beta|Release):\s*$", line)
        if m:
            config = m.group(1)
        if "Info-Debug.plist" in line and config != "Debug":
            problems.append(f"ios/project.yml: Info-Debug.plist used outside the Debug configuration ({line.strip()})")
    return problems


def check_plists(root: Path) -> list[str]:
    problems: list[str] = []
    for rel in SHIPPING_PLISTS:
        p = root / rel
        if p.exists():
            problems += [f"{rel}: {m}" for m in ats_problems(_plist(p), allow=())]
    debug = root / DEBUG_PLIST
    if debug.exists():
        problems += [f"{DEBUG_PLIST}: {m}" for m in ats_problems(_plist(debug), allow=("NSAllowsLocalNetworking",))]
    project = root / "ios" / "project.yml"
    if project.exists():
        problems += check_project_yml(project.read_text())
    return problems


def check_swift(root: Path) -> list[str]:
    problems: list[str] = []
    base = root / "ios"
    if not base.exists():
        return problems
    for path in sorted(base.rglob("*.swift")):
        parts = path.relative_to(root).parts
        if any(p in ("Tests", "UITests", ".build", "DerivedData", ".swiftpm") for p in parts):
            continue
        for n, line in enumerate(path.read_text(errors="replace").splitlines(), 1):
            if "tls-reviewed:" in line:
                continue
            code = line.split("//")[0]
            for pattern, why in SWIFT_PATTERNS:
                if pattern.search(code):
                    problems.append(f"{'/'.join(parts)}:{n}: {why}")
    return problems


def main(argv: list[str]) -> int:
    root = Path(argv[1]) if len(argv) > 1 else Path(__file__).resolve().parent.parent
    problems = check_plists(root) + check_swift(root)
    for p in problems:
        print(f"TLS check: {p}", file=sys.stderr)
    if problems:
        print(f"TLS check: FAILED ({len(problems)} problem(s))", file=sys.stderr)
        return 1
    print("TLS check: ok (no ATS exceptions in shipping plists, no trust-challenge handling, no TLS downgrade)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
