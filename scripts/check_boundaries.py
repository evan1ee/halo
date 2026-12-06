#!/usr/bin/env python3
"""Module boundary and forbidden-pattern checks for Halo's Swift packages.

Enforces the import rules of docs/architecture/MODULE_BOUNDARIES.md §2 and the source patterns
forbidden by AGENTS.md §17 that a grep can find reliably. The compiler already rejects imports a
package doesn't declare; this script also catches a manifest that declares a forbidden dependency.

Rules for the adapter's public API (no upstream type in a public/package signature) are added with
HaloMatrixAdapter in M0b, when there is an adapter to check.

Usage: scripts/check-boundaries.sh [repository root]. Exit code 0 = clean, 1 = violations (printed).
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
PACKAGES = ROOT / "ios" / "Packages"
FEATURES = PACKAGES / "Features"

APPLE_UI = {"SwiftUI", "UIKit", "UserNotifications"}
INFRASTRUCTURE = {"HaloMatrixAdapter", "HaloPersistence", "HaloPlatform"}
HALO_MODULES = {"HaloFoundation", "HaloDomain", "HaloApplication", "HaloDesignSystem", "HaloBotRendering",
                "HaloLifeRendering", "HaloCardRendering", "HaloTestSupport"} | INFRASTRUCTURE

# swift-crypto (D187): `Crypto` is allowed in HaloDomain only (Halo Coin hashes, ADR-0032). `CryptoKit` doesn't build on Linux and
# `CryptoExtras` isn't an approved dependency, so neither may appear in the Linux-buildable layers.
APPLE_ONLY_CRYPTO = {"CryptoKit", "CryptoExtras", "_CryptoExtras"}
CRYPTO_ALL = {"Crypto"} | APPLE_ONLY_CRYPTO

# module → (forbidden imports, reason). Feature* modules are handled separately.
RULES: dict[str, tuple[set[str], str]] = {
    "HaloFoundation": (HALO_MODULES - {"HaloFoundation"} | APPLE_UI | {"GRDB", "MatrixRustSDK"} | CRYPTO_ALL,
                       "HaloFoundation is the base and imports nothing from Halo"),
    "HaloDomain": (HALO_MODULES - {"HaloFoundation", "HaloDomain"} | APPLE_UI | {"GRDB", "MatrixRustSDK"} | APPLE_ONLY_CRYPTO,
                   "HaloDomain imports only HaloFoundation and swift-crypto's Crypto (D187)"),
    "HaloApplication": (INFRASTRUCTURE | APPLE_UI | {"HaloDesignSystem", "HaloBotRendering", "HaloLifeRendering", "HaloCardRendering", "GRDB", "MatrixRustSDK"} | CRYPTO_ALL,
                        "HaloApplication uses ports, not infrastructure, UI frameworks or crypto libraries"),
    "HaloTestSupport": ({"HaloApplication"} | INFRASTRUCTURE | {"MatrixRustSDK"} | CRYPTO_ALL,
                        "HaloTestSupport depends only on HaloDomain and HaloFoundation"),
    "HaloPersistence": ({"MatrixRustSDK", "HaloApplication"} | APPLE_UI, "HaloPersistence implements ports only"),
    "HaloPlatform": ({"MatrixRustSDK", "HaloApplication", "GRDB"}, "HaloPlatform implements ports only"),
    "HaloDesignSystem": (HALO_MODULES - {"HaloFoundation", "HaloDesignSystem"} | {"MatrixRustSDK", "GRDB"},
                         "HaloDesignSystem has no business logic"),
    "HaloBotRendering": (HALO_MODULES - {"HaloFoundation", "HaloDomain", "HaloDesignSystem", "HaloBotRendering"}
                         | {"MatrixRustSDK", "GRDB"}, "HaloBotRendering depends on HaloDomain + HaloDesignSystem (D19)"),
    "HaloLifeRendering": (HALO_MODULES - {"HaloFoundation", "HaloDomain", "HaloDesignSystem", "HaloLifeRendering"}
                          | {"MatrixRustSDK", "GRDB"}, "HaloLifeRendering depends on HaloDomain + HaloDesignSystem (ADR-0029)"),
    "HaloCardRendering": (HALO_MODULES - {"HaloFoundation", "HaloDomain", "HaloDesignSystem", "HaloCardRendering"}
                          | {"MatrixRustSDK", "GRDB"}, "HaloCardRendering depends on HaloDomain + HaloDesignSystem (ADR-0030)"),
}

IMPORT_RE = re.compile(r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?([A-Za-z_][\w]*)", re.M)
PRINT_RE = re.compile(r"(?<![\w.])print\(")
TRY_BANG_RE = re.compile(r"\btry!")

violations: list[str] = []


def strip_comments_and_strings(source: str) -> str:
    source = re.sub(r"/\*.*?\*/", "", source, flags=re.S)
    source = re.sub(r'"""(?:.|\n)*?"""', '""', source)
    source = re.sub(r'"(?:\\.|[^"\\\n])*"', '""', source)
    return re.sub(r"//[^\n]*", "", source)


def module_of(path: Path) -> tuple[str, bool] | None:
    """(module name, is test code) for a Swift file under ios/Packages, else None."""
    rel = path.relative_to(PACKAGES).parts
    if len(rel) < 4:
        return None
    # Two-manifest layout (ADR-0022): ios/Packages/<Package>/{Sources,Tests}/<Target>/...
    kind, target = rel[1], rel[2]
    if kind not in ("Sources", "Tests"):
        return None
    is_test = kind == "Tests"
    module = target[:-5] if is_test and target.endswith("Tests") else target
    return module, is_test


def check_file(path: Path) -> None:
    info = module_of(path)
    if info is None:
        return
    module, is_test = info
    code = strip_comments_and_strings(path.read_text())
    imports = set(IMPORT_RE.findall(code))
    where = path.relative_to(ROOT)

    if "MatrixRustSDK" in imports and module != "HaloMatrixAdapter":
        violations.append(f"{where}: imports MatrixRustSDK outside HaloMatrixAdapter (AGENTS.md §4.3)")
    if not is_test:
        if module in RULES:
            forbidden, reason = RULES[module]
            for name in sorted(imports & forbidden):
                violations.append(f"{where}: imports {name} — {reason}")
        if module.startswith("Feature"):
            for name in sorted(imports & INFRASTRUCTURE):
                violations.append(f"{where}: feature imports {name} — features use HaloApplication, not infrastructure")
            for name in sorted(i for i in imports if i.startswith("Feature") and i != module):
                violations.append(f"{where}: feature imports another feature ({name}) — navigate through HaloApplication routes")
            if re.search(r"\bReadStatePolicy\b", code):
                violations.append(f"{where}: feature calls ReadStatePolicy directly — consume ReadStateCoordinator instead (R-05, AGENTS.md §4.2)")
        if PRINT_RE.search(code):
            violations.append(f"{where}: print( in production code — use HaloLog (AGENTS.md §17)")
        if TRY_BANG_RE.search(code):
            violations.append(f"{where}: try! in production code (AGENTS.md §17)")
    elif module == "HaloTestSupport" and "HaloApplication" in imports:
        violations.append(f"{where}: HaloTestSupport must not import HaloApplication (package cycle)")


TARGET_BLOCK_RE = re.compile(
    r'\.target\(\s*name:\s*"(\w+)"(.*?)(?=\n\s*\.(?:target|testTarget)\(|\n\s*\]|\Z)',
    re.S,
)


def check_manifests() -> None:
    """A manifest target must not declare a dependency its module may not import."""
    for manifest in sorted(PACKAGES.glob("*/Package.swift")):
        if ".build" in manifest.parts:
            continue
        text = manifest.read_text()
        for module, body in TARGET_BLOCK_RE.findall(text):
            deps_match = re.search(r"dependencies:\s*\[([^\]]*)\]", body, flags=re.S)
            if not deps_match:
                continue
            deps_block = deps_match.group(1)
            declared = set(re.findall(r'\.product\(\s*name:\s*"(\w+)"', deps_block))
            declared |= set(re.findall(r'(?<!name:\s)(?<!package:\s)"(\w+)"', deps_block))
            # Remove package names that appeared in `package: "HaloCore"` etc.
            pkg_names = set(re.findall(r'package:\s*"([^"]+)"', deps_block))
            declared -= pkg_names
            forbidden = RULES.get(module, (set(), ""))[0]
            if module.startswith("Feature"):
                forbidden = INFRASTRUCTURE | {"MatrixRustSDK", "GRDB"}
                for other in sorted(d for d in declared if d.startswith("Feature") and d != module):
                    violations.append(
                        f"{manifest.relative_to(ROOT)}: target {module} declares feature dependency {other}"
                    )
            for name in sorted(declared & forbidden):
                violations.append(
                    f"{manifest.relative_to(ROOT)}: target {module} declares {name}, which {module} may not depend on"
                )


PUBLIC_DECL_RE = re.compile(r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:public|open)\b[^\n{=]*", re.M)
PUBLIC_TYPE_RE = re.compile(
    r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:public|open)\s+"
    r"(?:(?:indirect|final|nonisolated|distributed)\s+)*"
    r"(?:class|struct|enum|protocol|actor|typealias)\s+([A-Z]\w*)",
    re.M,
)
FEATURE_NAME_RE = re.compile(r"^Feature[A-Z][A-Za-z0-9]*$")
LAYER_NAME_RE = re.compile(r"^Halo[A-Z][A-Za-z0-9]*$")
SDK_TYPE_RE = re.compile(r"^(?:public|open)\s+(?:indirect\s+)?(?:final\s+)?(?:class|struct|enum|protocol|typealias)\s+([A-Z]\w*)", re.M)
APPLE_PKG = PACKAGES / "HaloApple"
ADAPTER_SRC = APPLE_PKG / "Sources" / "HaloMatrixAdapter"
SDK_SOURCES = APPLE_PKG / ".build" / "checkouts" / "matrix-rust-components-swift" / "Sources" / "MatrixRustSDK"
adapter_api_skipped = False


def check_module_naming() -> None:
    """Enforce MODULE_BOUNDARIES.md §1 'Module naming' (D86)."""
    modules: list[tuple[str, Path]] = []
    for pkg in sorted(PACKAGES.iterdir()):
        if not pkg.is_dir() or pkg.name.startswith("."):
            continue
        if not LAYER_NAME_RE.match(pkg.name):
            violations.append(
                f"{pkg.relative_to(ROOT)}: package '{pkg.name}' must match Halo<Layer> "
                "(MODULE_BOUNDARIES.md §1)"
            )
        sources_dir = pkg / "Sources"
        if not sources_dir.is_dir():
            continue
        for target in sorted(sources_dir.iterdir()):
            if not target.is_dir() or target.name.startswith("."):
                continue
            modules.append((target.name, target))
            if target.name.startswith("Feature"):
                if not FEATURE_NAME_RE.match(target.name):
                    violations.append(
                        f"{target.relative_to(ROOT)}: feature module '{target.name}' must match Feature<Area> "
                        "(MODULE_BOUNDARIES.md §1)"
                    )
            elif not LAYER_NAME_RE.match(target.name):
                violations.append(
                    f"{target.relative_to(ROOT)}: module '{target.name}' must match Halo<Layer> or Feature<Area> "
                    "(MODULE_BOUNDARIES.md §1)"
                )

    core_types: dict[str, Path] = {}
    for core_mod in ("HaloDomain", "HaloApplication"):
        src_dir = PACKAGES / "HaloCore" / "Sources" / core_mod
        if not src_dir.exists():
            continue
        for swift_file in sorted(src_dir.rglob("*.swift")):
            code = strip_comments_and_strings(swift_file.read_text())
            for type_name in PUBLIC_TYPE_RE.findall(code):
                core_types.setdefault(type_name, swift_file)

    for mod_name, mod_path in modules:
        if mod_name in core_types:
            decl_where = core_types[mod_name].relative_to(ROOT)
            violations.append(
                f"{mod_path.relative_to(ROOT)}: module name '{mod_name}' collides with public type in "
                f"{decl_where} (MODULE_BOUNDARIES.md §1)"
            )


def check_adapter_public_api() -> None:
    """No upstream type may appear in a public signature of HaloMatrixAdapter (AGENTS.md §4.3, §17).

    The upstream type names are read from the resolved SDK checkout, so the rule stays exact when the SDK
    is bumped. Without a checkout (e.g. Linux CI) it can't run, and says so."""
    global adapter_api_skipped
    if not SDK_SOURCES.exists() or not ADAPTER_SRC.exists():
        adapter_api_skipped = True
        return
    names = {n for f in SDK_SOURCES.glob("*.swift") for n in SDK_TYPE_RE.findall(f.read_text())}
    # Halo domain types that share a name with an upstream type are fine only when module-qualified.
    for path in sorted(ADAPTER_SRC.rglob("*.swift")):
        code = strip_comments_and_strings(path.read_text())
        for decl in PUBLIC_DECL_RE.findall(code):
            tokens = set(re.findall(r"(?<![\w.])([A-Z]\w*)", decl))
            for name in sorted(tokens & names):
                violations.append(f"{path.relative_to(ROOT)}: public signature mentions upstream type {name}: `{decl.strip()}`")


# Composition roots are wiring (AGENTS.md §5, audit F-02): behaviour lives in a package where it is unit-tested. The only reference
# types a root may declare are its object graph, the OS entry points it must subclass, and `…Box` holders that hand a reference
# across isolation. Anything else (a coordinator, an engine, a store) belongs in HaloApplication or a feature.
COMPOSITION_ROOTS = ("App", "NotificationService", "ShareExtension", "WidgetExtension")
# AppServices (process-wide) and AppShell (the accounts' scopes) are the object graph with AppRoot since ADR-0031.
ROOT_TYPES_ALLOWED = {"AppRoot", "AppServices", "AppShell", "PushDelegate", "BackgroundTaskLease", "NotificationService", "ShareViewController"}
ROOT_TYPE_RE = re.compile(r"^\s*(?:@\w+\s+)*(?:(?:public|private|fileprivate|internal|final)\s+)*(?:class|actor)\s+([A-Z]\w*)", re.M)


def check_composition_roots() -> None:
    for folder in COMPOSITION_ROOTS:
        base = ROOT / "ios" / folder
        if not base.exists():
            continue
        for path in sorted(base.rglob("*.swift")):
            code = strip_comments_and_strings(path.read_text())
            for name in ROOT_TYPE_RE.findall(code):
                if name in ROOT_TYPES_ALLOWED or name.endswith("Box"):
                    continue
                violations.append(
                    f"{path.relative_to(ROOT)}: composition root declares class/actor {name}; move behaviour into "
                    "HaloApplication or a feature (AGENTS.md §5, audit F-02)")
            if folder == "App" and re.search(r"\bReadStatePolicy\b", code):
                violations.append(
                    f"{path.relative_to(ROOT)}: ios/App calls ReadStatePolicy directly — consume ReadStateCoordinator instead"
                )


UNTYPED_THROWS_RE = re.compile(r"\)\s*(?:async\s+)?throws(?!\s*\(\s*HaloError\s*\))\b")
NSE_FORBIDDEN_RE = re.compile(
    r"\b(SyncService|SyncPort|ReadMarkerPort|sendReceipt|markRoomRead|setFullyRead|setMarkedUnread|markAllRead)\b"
)
BADGE_API_RE = re.compile(r"\b(setBadgeCount\s*\(|applicationIconBadgeNumber\b)")
PUSH_COUNT_RE = re.compile(r'"unread_count"|\baps\.badge\b')
COMBINE_IMPORT_RE = re.compile(r"^\s*import\s+Combine\b")
SEMAPHORE_RE = re.compile(r"\bDispatchSemaphore\b")
EMPTY_FATAL_RE = re.compile(r'\bfatalError\s*\(\s*(?:""\s*)?\)')
EMPTY_CATCH_RE = re.compile(r"\bcatch\b[^{]*\{\s*\}")
UNSAFE_CONCURRENCY_RE = re.compile(r"@unchecked\s+Sendable\b|nonisolated\(unsafe\)")
WEAK_KEYCHAIN_RE = re.compile(
    r"\b(kSecAttrAccessibleAlways(?:ThisDeviceOnly)?|kSecAttrAccessibleAfterFirstUnlock(?!ThisDeviceOnly)|"
    r"kSecAttrAccessibleWhenUnlocked(?!ThisDeviceOnly))\b"
)
SYNC_KEYCHAIN_TRUE_RE = re.compile(r"kSecAttrSynchronizable[^=\n:]*[:=]\s*(?:true|kCFBooleanTrue)\b")
VM_DECL_RE = re.compile(
    r"(?:^|\n)((?:[^\S\n]*@\w+(?:\([^)]*\))?[^\S\n]*\n?)*"
    r"[^\S\n]*(?:(?:public|package|internal|private|fileprivate|final)\s+)*class\s+(\w+ViewModel)\b[^\n{]*)"
)
EXT_PKG_RE = re.compile(r'\.package\(\s*url:\s*"([^"]+)"\s*,\s*([^)]+)\)')
MSC4268_TEST_ONLY_FILE = Path("ios/Packages/HaloApple/Sources/HaloMatrixAdapter/Session/MatrixSessionPort.swift")
MSC4268_ENABLE_CALL_RE = re.compile(r"\benableShareHistoryOnInvite\b")
MSC4268_TRUE_ARG_RE = re.compile(r"\bsharesHistoryOnInvite\s*:\s*true\b")
DIRECT_HTTP_RE = re.compile(
    r"\b(URLSession|URLSessionConfiguration|NSURLConnection|CFHTTPMessage|CFReadStreamCreateForHTTPRequest)\b"
)
DIRECT_HTTP_ALLOWLIST = frozenset({
    Path("ios/Packages/HaloApple/Sources/HaloMatrixAdapter/Account/MatrixDevicesPort.swift"),
    Path("ios/Packages/HaloApple/Sources/HaloMatrixAdapter/Support/ServerAccountData.swift"),
    Path("ios/Packages/HaloApple/Sources/HaloPlatform/KlipyClient.swift"),
})
KLIPY_FORBIDDEN_AUTH_RE = re.compile(
    r"\b(MatrixSessionPort|SessionPort|KeychainPort|StoredSession|accessToken|refreshToken|oauthData)\b"
)


_COMMENT_OR_STRING_RE = re.compile(
    r'"""(?:.|\n)*?"""|"(?:\\.|[^"\\\n])*"|/\*.*?\*/|//[^\n]*',
    re.S,
)


def _strip_comments_keep_strings(source: str) -> str:
    def repl(m: re.Match[str]) -> str:
        s = m.group(0)
        return s if s.startswith('"') else ""
    return _COMMENT_OR_STRING_RE.sub(repl, source)


def _prod_swift_files() -> list[Path]:
    ios_dir = ROOT / "ios"
    if not ios_dir.exists():
        return []
    out: list[Path] = []
    for path in sorted(ios_dir.rglob("*.swift")):
        parts = path.relative_to(ROOT).parts
        if any(p in ("Tests", "UITests", ".build", "DerivedData", ".swiftpm") for p in parts):
            continue
        if path.name == "Package.swift":
            continue
        out.append(path)
    return out


def check_ports_typed_throws() -> None:
    """Every throwing declaration in HaloDomain/Ports must use typed throws(HaloError)."""
    ports_dir = PACKAGES / "HaloCore" / "Sources" / "HaloDomain" / "Ports"
    if not ports_dir.exists():
        return
    for path in sorted(ports_dir.rglob("*.swift")):
        code = strip_comments_and_strings(path.read_text())
        if UNTYPED_THROWS_RE.search(code):
            violations.append(
                f"{path.relative_to(ROOT)}: port method uses untyped throws — use `throws(HaloError)`"
            )


def check_nse_rules() -> None:
    """NSE must never start SyncService or send read receipts."""
    nse_dir = ROOT / "ios" / "NotificationService"
    if not nse_dir.exists():
        return
    for path in sorted(nse_dir.rglob("*.swift")):
        code = strip_comments_and_strings(path.read_text())
        for m in NSE_FORBIDDEN_RE.finditer(code):
            violations.append(
                f"{path.relative_to(ROOT)}: NSE references forbidden symbol `{m.group(1)}` (no SyncService or receipts in NSE)"
            )


def check_viewmodel_rules() -> None:
    """Feature *ViewModel.swift: no SwiftUI/UIKit imports; class must be @MainActor @Observable final."""
    apple_src = APPLE_PKG / "Sources"
    if not apple_src.exists():
        return
    for path in sorted(apple_src.glob("Feature*/*ViewModel.swift")):
        raw = path.read_text()
        code = strip_comments_and_strings(raw)
        imports = set(IMPORT_RE.findall(code))
        for ui in sorted(imports & {"SwiftUI", "UIKit"}):
            violations.append(
                f"{path.relative_to(ROOT)}: ViewModel imports {ui} — keep UI frameworks in Views"
            )
        for m in VM_DECL_RE.finditer(code):
            decl, name = m.group(1), m.group(2)
            missing = []
            if "@MainActor" not in decl:
                missing.append("@MainActor")
            if "@Observable" not in decl:
                missing.append("@Observable")
            if not re.search(r"\bfinal\s+class\b", decl):
                missing.append("final")
            if missing:
                violations.append(
                    f"{path.relative_to(ROOT)}: {name} missing {', '.join(missing)}"
                )


def check_production_invariants() -> None:
    """Enforce single badge writer, no push payload counts, concurrency safety, and Keychain security."""
    allowed_badge_rel = Path("ios/Packages/HaloApple/Sources/HaloPlatform/SystemBadge.swift")
    for path in _prod_swift_files():
        rel = path.relative_to(ROOT)
        raw = path.read_text(errors="replace")
        lines = raw.splitlines()
        code_no_strings = strip_comments_and_strings(raw)
        code_with_strings = _strip_comments_keep_strings(raw)

        if rel != allowed_badge_rel and BADGE_API_RE.search(code_no_strings):
            violations.append(
                f"{rel}: sets OS badge outside HaloPlatform/SystemBadge.swift — route badge through BadgeCalculator/BadgePort"
            )
        if PUSH_COUNT_RE.search(code_with_strings):
            violations.append(
                f"{rel}: reads push payload unread/badge count — pushes are hints, never counts"
            )
        if SEMAPHORE_RE.search(code_no_strings):
            violations.append(f"{rel}: DispatchSemaphore is forbidden in production Swift")
        if EMPTY_FATAL_RE.search(code_with_strings):
            violations.append(f"{rel}: fatalError() without message is forbidden in production Swift")
        if EMPTY_CATCH_RE.search(raw):
            violations.append(
                f"{rel}: empty `catch {{}}` silently swallows errors — log, propagate, or explain with `/* best-effort: <reason> */`"
            )
        if WEAK_KEYCHAIN_RE.search(code_no_strings):
            violations.append(
                f"{rel}: weak Keychain accessibility attribute — use kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly"
            )
        if SYNC_KEYCHAIN_TRUE_RE.search(code_no_strings):
            violations.append(
                f"{rel}: kSecAttrSynchronizable must be false (no iCloud Keychain sync)"
            )

        for idx, line in enumerate(lines):
            stripped = line.strip()
            if stripped.startswith("//") or stripped.startswith("*"):
                continue
            if COMBINE_IMPORT_RE.match(line) and "combine-bridge:" not in line:
                violations.append(
                    f"{rel}:{idx + 1}: `import Combine` forbidden without `// combine-bridge: <reason>`"
                )
            if UNSAFE_CONCURRENCY_RE.search(line):
                code_part = line.split("//", 1)[0]
                if UNSAFE_CONCURRENCY_RE.search(code_part):
                    window = lines[max(0, idx - 3) : idx + 1]
                    if not any("//" in w for w in window):
                        violations.append(
                            f"{rel}:{idx + 1}: `@unchecked Sendable` / `nonisolated(unsafe)` requires an adjacent justification comment"
                        )


def check_msc4268_guard() -> None:
    """MSC4268 history sharing on invite must never be enabled in production builds."""
    for path in _prod_swift_files():
        rel = path.relative_to(ROOT)
        raw = path.read_text(errors="replace")
        code = strip_comments_and_strings(raw)

        if MSC4268_TRUE_ARG_RE.search(code):
            violations.append(
                f"{rel}: production code passes `sharesHistoryOnInvite: true` — MSC4268 history sharing is test-only"
            )
        if rel != MSC4268_TEST_ONLY_FILE and MSC4268_ENABLE_CALL_RE.search(code):
            violations.append(
                f"{rel}: calls `enableShareHistoryOnInvite` outside the `#if DEBUG` test-only hook in {MSC4268_TEST_ONLY_FILE}"
            )
        if rel == MSC4268_TEST_ONLY_FILE:
            # Ensure no public initializer or property exposes sharesHistoryOnInvite.
            for m in re.finditer(r"^\s*public\s+(?:init|func|var|let)\b[^{]*", code, flags=re.M | re.S):
                if "sharesHistoryOnInvite" in m.group(0):
                    violations.append(
                        f"{rel}: public API exposes `sharesHistoryOnInvite` — keep MSC4268 strictly internal/#if DEBUG test-only"
                    )
            # Every enableShareHistoryOnInvite call must reside inside an `#if DEBUG` branch (not `#else`).
            debug_stack: list[bool] = []
            for idx, line in enumerate(raw.splitlines(), 1):
                stripped = line.split("//", 1)[0].strip()
                if re.match(r"^#if\b", stripped):
                    debug_stack.append(bool(re.match(r"^#if\s+DEBUG\s*$", stripped)))
                elif re.match(r"^#elseif\b", stripped):
                    if debug_stack:
                        debug_stack[-1] = bool(re.match(r"^#elseif\s+DEBUG\s*$", stripped))
                elif re.match(r"^#else\b", stripped):
                    if debug_stack:
                        debug_stack[-1] = False
                elif re.match(r"^#endif\b", stripped):
                    if debug_stack:
                        debug_stack.pop()
                elif MSC4268_ENABLE_CALL_RE.search(stripped):
                    if not any(debug_stack):
                        violations.append(
                            f"{rel}:{idx}: `enableShareHistoryOnInvite` must be guarded by `#if DEBUG` so Release/Beta cannot enable MSC4268"
                        )


def check_direct_http_allowlist() -> None:
    """Closed allowlist for direct URLSession/HTTP networking in production Swift."""
    for path in _prod_swift_files():
        rel = path.relative_to(ROOT)
        if rel in DIRECT_HTTP_ALLOWLIST:
            continue
        code = strip_comments_and_strings(path.read_text(errors="replace"))
        found = sorted(set(DIRECT_HTTP_RE.findall(code)))
        if found:
            violations.append(
                f"{rel}: unauthorized direct HTTP usage ({', '.join(found)}) — route through Matrix SDK or obtain explicit allowlist approval"
            )


def check_klipy_isolation() -> None:
    """KLIPY production code must never touch Matrix session/auth credentials."""
    for path in _prod_swift_files():
        if "klipy" not in path.name.lower():
            continue
        rel = path.relative_to(ROOT)
        code = strip_comments_and_strings(path.read_text(errors="replace"))
        imports = set(IMPORT_RE.findall(code))
        for bad_imp in sorted(imports & {"HaloMatrixAdapter", "MatrixRustSDK"}):
            violations.append(f"{rel}: KLIPY code must not import {bad_imp}")
        for m in KLIPY_FORBIDDEN_AUTH_RE.finditer(code):
            violations.append(
                f"{rel}: KLIPY code references forbidden credential/session symbol `{m.group(1)}`"
            )


def check_dependency_pins() -> None:
    """Every external SwiftPM dependency must pin an exact version and appear in scripts/allowed-deps.json."""
    allow_file = ROOT / "scripts" / "allowed-deps.json"
    allowed: dict | None = json.loads(allow_file.read_text()) if allow_file.exists() else None
    allowed_pkgs = (allowed or {}).get("swift_packages", {})
    allowed_lics = set((allowed or {}).get("allowed_licenses", []))
    forbidden_lics = set((allowed or {}).get("forbidden_licenses", []))

    for manifest in sorted(PACKAGES.glob("*/Package.swift")):
        if ".build" in manifest.parts:
            continue
        rel = manifest.relative_to(ROOT)
        text = _strip_comments_keep_strings(manifest.read_text())
        for url, spec in EXT_PKG_RE.findall(text):
            exact_m = re.search(r'exact:\s*"([^"]+)"', spec)
            if not exact_m:
                violations.append(
                    f"{rel}: dependency `{url}` must pin an `exact:` version (got `{spec.strip()}`)"
                )
                continue
            if allowed is not None:
                entry = allowed_pkgs.get(url)
                if entry is None:
                    violations.append(
                        f"{rel}: dependency `{url}` is not approved in scripts/allowed-deps.json"
                    )
                else:
                    ver = exact_m.group(1)
                    if entry.get("exact") != ver:
                        violations.append(
                            f"{rel}: dependency `{url}` version `{ver}` differs from scripts/allowed-deps.json (`{entry.get('exact')}`)"
                        )
                    lic = entry.get("license", "")
                    if lic in forbidden_lics or (allowed_lics and lic not in allowed_lics):
                        violations.append(
                            f"{rel}: dependency `{url}` has disallowed license `{lic}` in scripts/allowed-deps.json"
                        )


def main() -> int:
    if not PACKAGES.exists():
        print("check-boundaries: no ios/Packages yet — nothing to check")
        return 0
    for path in sorted(PACKAGES.rglob("*.swift")):
        if ".build" in path.parts or path.name == "Package.swift":
            continue
        check_file(path)
    check_module_naming()
    check_manifests()
    check_dependency_pins()
    check_ports_typed_throws()
    check_nse_rules()
    check_viewmodel_rules()
    check_production_invariants()
    check_msc4268_guard()
    check_direct_http_allowlist()
    check_klipy_isolation()
    check_adapter_public_api()
    check_composition_roots()
    if violations:
        print(f"check-boundaries: {len(violations)} violation(s)")
        for v in violations:
            print(f"  - {v}")
        return 1
    if adapter_api_skipped:
        print("check-boundaries: SKIPPED adapter public-API rule (no SDK checkout; run after `swift package resolve` in ios/Packages/HaloApple)")
    print("check-boundaries: all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
