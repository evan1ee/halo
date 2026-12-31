#!/usr/bin/env python3
"""Tests for scripts/validate_docs.py plain-text dangling document reference detection."""
from __future__ import annotations

import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import validate_docs as vd  # noqa: E402


class PlainTextDocRefTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self._tmp.name)
        (self.root / "docs" / "release").mkdir(parents=True)
        (self.root / "ios").mkdir(parents=True)
        (self.root / "ios" / "SDKVERSION.md").write_text("# SDK\n")
        (self.root / "docs" / "release" / "SHIP_CHECKLIST.md").write_text("# Ship\n")
        self.doc = self.root / "docs" / "release" / "APP_STORE_METADATA.md"
        self.doc.write_text("# App Store\n")

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_catches_dangling_plain_text_paths_and_bare_docs(self) -> None:
        text = (
            "Follow docs/development/BUILD_AND_RELEASE.md §3.\n"
            "Grounded in ../security/PRIVACY.md.\n"
            "Related: READ_RECEIPTS.md and PUSH_NOTIFICATIONS.md.\n"
        )
        problems = vd.find_dangling_plain_text_doc_refs(self.doc, text, self.root)
        self.assertEqual(len(problems), 4)
        self.assertTrue(any("BUILD_AND_RELEASE.md" in p for p in problems))
        self.assertTrue(any("../security/PRIVACY.md" in p for p in problems))
        self.assertTrue(any("READ_RECEIPTS.md" in p for p in problems))
        self.assertTrue(any("PUSH_NOTIFICATIONS.md" in p for p in problems))

    def test_accepts_existing_relative_and_root_relative_refs(self) -> None:
        text = "See `ios/SDKVERSION.md` and SHIP_CHECKLIST.md for details.\n"
        self.assertEqual(vd.find_dangling_plain_text_doc_refs(self.doc, text, self.root), [])

    def test_ignores_markdown_links_urls_fences_and_git_history_citations(self) -> None:
        text = (
            "Valid link label: [UNREAD_STATE.md](SHIP_CHECKLIST.md).\n"
            "External URL: https://example.org/docs/DELETED.md.\n"
            "Historical commit ref: 489b2d68:docs/security/PRIVACY.md.\n"
            "Inspect with `git show 489b2d68:HANDOFF.md`.\n"
            "```bash\n"
            "cat docs/deleted/EXAMPLE.md\n"
            "```\n"
        )
        self.assertEqual(vd.find_dangling_plain_text_doc_refs(self.doc, text, self.root), [])

    def test_repository_docs_have_no_dangling_refs(self) -> None:
        all_problems = []
        for f in vd.md_files():
            all_problems.extend(vd.find_dangling_plain_text_doc_refs(f, f.read_text(), vd.ROOT))
        self.assertEqual(all_problems, [])


class SdkVersionMetadataTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self._tmp.name)
        (self.root / "ios" / "SDKPatches").mkdir(parents=True)
        (self.root / "scripts").mkdir(parents=True)
        self.patch = self.root / "ios" / "SDKPatches" / "0001-test.patch"
        self.patch.write_bytes(b"diff --git a/x b/x\n")
        import hashlib
        self.sha = hashlib.sha256(self.patch.read_bytes()).hexdigest()
        (self.root / "scripts" / "allowed-deps.json").write_text(
            '{"swift_packages": {"git@github.com:evan1ee/matrix-rust-components-swift.git": {"exact": "26.11.17-halo.2"}}}\n'
        )

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_valid_sdkversion_metadata_passes(self) -> None:
        (self.root / "ios" / "SDKVERSION.md").write_text(
            f"package_version: 26.11.17-halo.2\nsdk_patch: ios/SDKPatches/0001-test.patch\nsdk_patch_sha256: {self.sha}\n"
        )
        self.assertEqual(vd.validate_sdkversion_metadata(self.root), [])

    def test_catches_sha256_mismatch_and_version_drift(self) -> None:
        (self.root / "ios" / "SDKVERSION.md").write_text(
            "package_version: 26.11.17-halo.99\nsdk_patch: ios/SDKPatches/0001-test.patch\nsdk_patch_sha256: deadbeef\n"
        )
        problems = vd.validate_sdkversion_metadata(self.root)
        self.assertEqual(len(problems), 2)
        self.assertTrue(any("sdk_patch_sha256 mismatch" in p for p in problems))
        self.assertTrue(any("allowed-deps.json" in p for p in problems))

    def test_catches_missing_patch_file(self) -> None:
        (self.root / "ios" / "SDKVERSION.md").write_text(
            "package_version: 26.11.17-halo.2\nsdk_patch: ios/SDKPatches/missing.patch\nsdk_patch_sha256: deadbeef\n"
        )
        problems = vd.validate_sdkversion_metadata(self.root)
        self.assertTrue(any("sdk_patch file not found" in p for p in problems))

    def test_checks_the_other_patches_too(self) -> None:
        for key in ("sdk_crypto_patch", "sdk_request_patch"):
            with self.subTest(key):
                (self.root / "ios" / "SDKVERSION.md").write_text(
                    f"package_version: 26.11.17-halo.2\nsdk_patch: ios/SDKPatches/0001-test.patch\nsdk_patch_sha256: {self.sha}\n"
                    f"{key}: ios/SDKPatches/0001-test.patch\n{key}_sha256: deadbeef\n"
                )
                problems = vd.validate_sdkversion_metadata(self.root)
                self.assertEqual(len(problems), 1)
                self.assertIn(f"{key}_sha256 mismatch", problems[0])

    def test_repository_sdkversion_metadata_is_valid(self) -> None:
        self.assertEqual(vd.validate_sdkversion_metadata(vd.ROOT), [])


if __name__ == "__main__":
    unittest.main()
