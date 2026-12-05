#!/usr/bin/env python3
"""Unit tests for scripts/check_boundaries.py, including MODULE_BOUNDARIES §1 naming rules."""
from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "check_boundaries.py"


class CheckBoundariesNamingTests(unittest.TestCase):
    def _run(self, root: Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), str(root)],
            capture_output=True,
            text=True,
            check=False,
        )

    def test_valid_tree_passes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            domain_src = root / "ios" / "Packages" / "HaloCore" / "Sources" / "HaloDomain"
            domain_src.mkdir(parents=True)
            (domain_src / "Room.swift").write_text("public struct Room: Sendable {}\n")
            feat_src = root / "ios" / "Packages" / "HaloApple" / "Sources" / "FeatureTimeline"
            feat_src.mkdir(parents=True)
            (feat_src / "View.swift").write_text("import HaloDomain\n")

            res = self._run(root)
            self.assertEqual(res.returncode, 0, res.stdout + res.stderr)

    def test_logic_type_in_composition_root_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "ios" / "Packages").mkdir(parents=True)
            app = root / "ios" / "App"
            app.mkdir(parents=True)
            (app / "AppRoot.swift").write_text("@MainActor\nfinal class AppRoot {}\nfinal class RecordsBox: Sendable {}\n")
            self.assertEqual(self._run(root).returncode, 0)
            (app / "Search.swift").write_text("@MainActor\nfinal class MessageSearchEngine {}\n")
            res = self._run(root)
            self.assertEqual(res.returncode, 1, res.stdout)
            self.assertIn("MessageSearchEngine", res.stdout)

    def test_bad_feature_name_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "ios" / "Packages" / "HaloApple" / "Sources" / "Timeline").mkdir(parents=True)
            res = self._run(root)
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("module 'Timeline' must match Halo<Layer> or Feature<Area>", res.stdout)

    def test_bad_layer_name_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "ios" / "Packages" / "CoreUtils" / "Sources" / "CoreUtils").mkdir(parents=True)
            res = self._run(root)
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("package 'CoreUtils' must match Halo<Layer>", res.stdout)

    def test_module_name_colliding_with_domain_type_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            domain_src = root / "ios" / "Packages" / "HaloCore" / "Sources" / "HaloDomain"
            domain_src.mkdir(parents=True)
            (domain_src / "FeatureChat.swift").write_text("public struct FeatureChat: Sendable {}\n")
            (root / "ios" / "Packages" / "HaloApple" / "Sources" / "FeatureChat").mkdir(parents=True)

            res = self._run(root)
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("module name 'FeatureChat' collides with public type", res.stdout)

    def test_manifest_forbidden_target_dependency_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            pkg = root / "ios" / "Packages" / "HaloApple"
            (pkg / "Sources" / "FeatureTimeline").mkdir(parents=True)
            (pkg / "Package.swift").write_text(
                'let package = Package(targets: [\n'
                '    .target(name: "FeatureTimeline", dependencies: ["HaloMatrixAdapter"]),\n'
                '])\n'
            )
            res = self._run(root)
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("target FeatureTimeline declares HaloMatrixAdapter", res.stdout)


    def _core_tree(self, root: Path, module: str, imports: str) -> None:
        src = root / "ios" / "Packages" / "HaloCore" / "Sources" / module
        src.mkdir(parents=True)
        (src / "File.swift").write_text(imports + "\nstruct Probe {}\n")

    def test_domain_may_import_swift_crypto(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._core_tree(root, "HaloDomain", "import Crypto\nimport HaloFoundation")
            res = self._run(root)
            self.assertNotIn("imports Crypto", res.stdout)

    def test_domain_may_not_import_cryptokit(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._core_tree(root, "HaloDomain", "import CryptoKit")
            res = self._run(root)
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("imports CryptoKit", res.stdout)

    def test_application_may_not_import_crypto(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._core_tree(root, "HaloApplication", "import Crypto")
            res = self._run(root)
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("imports Crypto", res.stdout)

    def test_port_untyped_throws_fails_and_typed_passes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            ports = root / "ios" / "Packages" / "HaloCore" / "Sources" / "HaloDomain" / "Ports"
            ports.mkdir(parents=True)
            (ports / "GoodPort.swift").write_text("public protocol GoodPort { func run() async throws(HaloError) }\n")
            self.assertEqual(self._run(root).returncode, 0)
            (ports / "BadPort.swift").write_text("public protocol BadPort { func run() async throws }\n")
            res = self._run(root)
            self.assertEqual(res.returncode, 1, res.stdout)
            self.assertIn("untyped throws", res.stdout)

    def test_nse_forbidden_symbols_fail(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "ios" / "Packages").mkdir(parents=True)
            nse = root / "ios" / "NotificationService"
            nse.mkdir(parents=True)
            (nse / "NotificationService.swift").write_text("func f(p: ReadMarkerPort) async { _ = p.sendReceipt }\n")
            res = self._run(root)
            self.assertEqual(res.returncode, 1, res.stdout)
            self.assertIn("NSE references forbidden symbol", res.stdout)

    def test_badge_set_outside_system_badge_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            feat = root / "ios" / "Packages" / "HaloApple" / "Sources" / "FeatureRoomList"
            feat.mkdir(parents=True)
            (feat / "Bad.swift").write_text("func f() { center.setBadgeCount(3) }\n")
            res = self._run(root)
            self.assertEqual(res.returncode, 1, res.stdout)
            self.assertIn("sets OS badge outside HaloPlatform/SystemBadge.swift", res.stdout)

    def test_push_payload_count_read_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "ios" / "Packages").mkdir(parents=True)
            nse = root / "ios" / "NotificationService"
            nse.mkdir(parents=True)
            (nse / "Push.swift").write_text('let n = info["unread_count"] as? Int\n')
            res = self._run(root)
            self.assertEqual(res.returncode, 1, res.stdout)
            self.assertIn("reads push payload unread/badge count", res.stdout)

    def test_viewmodel_invariants(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            feat = root / "ios" / "Packages" / "HaloApple" / "Sources" / "FeatureDemo"
            feat.mkdir(parents=True)
            (feat / "DemoViewModel.swift").write_text(
                "import SwiftUI\npublic class DemoViewModel {}\n"
            )
            res = self._run(root)
            self.assertEqual(res.returncode, 1, res.stdout)
            self.assertIn("ViewModel imports SwiftUI", res.stdout)
            self.assertIn("DemoViewModel missing @MainActor, @Observable, final", res.stdout)

            (feat / "DemoViewModel.swift").write_text(
                "import Observation\n@MainActor @Observable\npublic final class DemoViewModel {}\n"
            )
            res = self._run(root)
            self.assertEqual(res.returncode, 0, res.stdout)

    def test_concurrency_and_keychain_rules(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            plat = root / "ios" / "Packages" / "HaloApple" / "Sources" / "HaloPlatform"
            plat.mkdir(parents=True)
            (plat / "Bad.swift").write_text(
                "import Combine\n"
                "let s = DispatchSemaphore(value: 0)\n"
                "struct Box: @unchecked Sendable {}\n"
                "let a = kSecAttrAccessibleAlways\n"
                "let q: [String: Any] = [kSecAttrSynchronizable as String: true]\n"
                "do { try work() } catch {}\n"
            )
            res = self._run(root)
            self.assertEqual(res.returncode, 1, res.stdout)
            self.assertIn("import Combine", res.stdout)
            self.assertIn("DispatchSemaphore", res.stdout)
            self.assertIn("@unchecked Sendable", res.stdout)
            self.assertIn("weak Keychain accessibility", res.stdout)
            self.assertIn("kSecAttrSynchronizable must be false", res.stdout)
            self.assertIn("empty `catch {}`", res.stdout)

    def test_dependency_pinning_and_allowlist(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            pkg = root / "ios" / "Packages" / "HaloCore"
            (pkg / "Sources" / "HaloFoundation").mkdir(parents=True)
            (root / "scripts").mkdir(parents=True)
            (root / "scripts" / "allowed-deps.json").write_text(
                '{"allowed_licenses": ["MIT"], "forbidden_licenses": ["AGPL"], '
                '"swift_packages": {"https://example.com/ok.git": {"exact": "1.0.0", "license": "MIT"}}}\n'
            )
            (pkg / "Package.swift").write_text(
                'let p = Package(dependencies: [.package(url: "https://example.com/ok.git", from: "1.0.0")])\n'
            )
            res = self._run(root)
            self.assertEqual(res.returncode, 1, res.stdout)
            self.assertIn("must pin an `exact:` version", res.stdout)

            (pkg / "Package.swift").write_text(
                'let p = Package(dependencies: [.package(url: "https://example.com/unapproved.git", exact: "1.0.0")])\n'
            )
            res = self._run(root)
            self.assertEqual(res.returncode, 1, res.stdout)
            self.assertIn("not approved in scripts/allowed-deps.json", res.stdout)

            (pkg / "Package.swift").write_text(
                'let p = Package(dependencies: [.package(url: "https://example.com/ok.git", exact: "1.0.0")])\n'
            )
            res = self._run(root)
            self.assertEqual(res.returncode, 0, res.stdout)

if __name__ == "__main__":
    unittest.main()
