#!/usr/bin/env python3
"""Unit tests for scripts/check_tls.py (M18-12)."""
from __future__ import annotations

import plistlib
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "check_tls.py"
CLEAN_YML = (
    "        Debug:\n          INFOPLIST_FILE: App/Support/Info-Debug.plist\n"
    "        Release:\n          INFOPLIST_FILE: App/Support/Info.plist\n"
)


def make_tree(root: Path, *, shipping_ats=None, debug_ats=None, swift="", yml=CLEAN_YML,
              swift_dir="Packages/X/Sources/X") -> None:
    (root / "ios/App/Support").mkdir(parents=True)
    (root / "ios/NotificationService").mkdir(parents=True)
    for rel, ats in (("ios/App/Support/Info.plist", shipping_ats), ("ios/App/Support/Info-Debug.plist", debug_ats),
                     ("ios/NotificationService/Info.plist", None)):
        data: dict = {"CFBundleName": "x"}
        if ats is not None:
            data["NSAppTransportSecurity"] = ats
        (root / rel).write_bytes(plistlib.dumps(data))
    (root / "ios/project.yml").write_text(yml)
    d = root / "ios" / swift_dir
    d.mkdir(parents=True)
    (d / "A.swift").write_text(swift)


class CheckTLSTests(unittest.TestCase):
    def run_check(self, **kw) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as tmp:
            make_tree(Path(tmp), **kw)
            return subprocess.run([sys.executable, str(SCRIPT), tmp], capture_output=True, text=True, check=False)

    def test_clean_tree_passes(self) -> None:
        r = self.run_check(debug_ats={"NSAllowsLocalNetworking": True}, swift="let x = 1\n")
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_local_networking_allowed_in_debug_only(self) -> None:
        r = self.run_check(shipping_ats={"NSAllowsLocalNetworking": True})
        self.assertEqual(r.returncode, 1)
        self.assertIn("Info.plist: NSAllowsLocalNetworking", r.stderr)

    def test_arbitrary_loads_fail_everywhere(self) -> None:
        self.assertEqual(self.run_check(shipping_ats={"NSAllowsArbitraryLoads": True}).returncode, 1)
        self.assertEqual(self.run_check(debug_ats={"NSAllowsArbitraryLoads": True}).returncode, 1)

    def test_insecure_exception_domain_fails(self) -> None:
        ats = {"NSExceptionDomains": {"example.com": {"NSExceptionAllowsInsecureHTTPLoads": True}}}
        self.assertEqual(self.run_check(shipping_ats=ats).returncode, 1)

    def test_debug_plist_in_release_config_fails(self) -> None:
        yml = "        Release:\n          INFOPLIST_FILE: App/Support/Info-Debug.plist\n"
        self.assertEqual(self.run_check(yml=yml).returncode, 1)

    def test_accept_all_trust_handler_fails(self) -> None:
        swift = (
            "func urlSession(_ s: URLSession, didReceive challenge: URLAuthenticationChallenge,\n"
            "  completionHandler: (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {\n"
            "  completionHandler(.useCredential, URLCredential(trust: challenge.protectionSpace.serverTrust!))\n}\n"
        )
        r = self.run_check(swift=swift)
        self.assertEqual(r.returncode, 1)
        self.assertIn("A.swift:1", r.stderr)

    def test_sdk_ssl_disable_and_tls_downgrade_fail(self) -> None:
        self.assertEqual(self.run_check(swift="builder.disableSslVerification()\n").returncode, 1)
        self.assertEqual(self.run_check(swift="cfg.tlsMinimumSupportedProtocolVersion = .TLSv11\n").returncode, 1)

    def test_tests_are_ignored_and_reviewed_marker_is_honoured(self) -> None:
        r = self.run_check(swift="x.disableSslVerification()\n", swift_dir="Packages/X/Tests/XTests")
        self.assertEqual(r.returncode, 0)
        r = self.run_check(swift="x.disableSslVerification() // tls-reviewed: local CA\n")
        self.assertEqual(r.returncode, 0)

    def test_comments_are_ignored(self) -> None:
        self.assertEqual(self.run_check(swift="// never call disable_ssl_verification\n").returncode, 0)


if __name__ == "__main__":
    unittest.main()
