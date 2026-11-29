#!/usr/bin/env python3
"""Rebuilds every String Catalog from what the compiler extracts (AC-UX-10, TEST_STRATEGY §7c).

Run after adding, changing or removing a user-facing string:

    scripts/sync-strings.py [--device "iPhone 17"]

It builds the app and the Apple package with string extraction turned on, merges the extracted keys into each module's
`Localizable.xcstrings` (existing translations and plural forms stay), removes keys nothing uses any more, and writes the
English plural forms listed in PLURALS below. macOS with Xcode only; `scripts/check_localisation.py` checks the result anywhere.
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IOS = ROOT / "ios"
sys.path.insert(0, str(ROOT / "scripts"))
from check_localisation import PLURALS, catalogs  # noqa: E402

def run(command: list[str], cwd: Path) -> None:
    print("+", " ".join(command[:6]), "…", flush=True)
    result = subprocess.run(command, cwd=cwd, capture_output=True, text=True)
    if result.returncode:
        lines = [line for line in (result.stdout + result.stderr).splitlines() if "error:" in line]
        sys.exit("\n".join(lines[:40]) or result.stderr[-4000:])


def stringsdata(derived: Path, target: str) -> list[str]:
    """The files the compiler wrote for `target` (never its test bundle, which has its own `<name>Tests-…build` folder)."""
    found = [
        str(path)
        for pattern in (f"*.build/*/{target}-t.build/**/*.stringsdata", f"*.build/*/{target}.build/**/*.stringsdata")
        for path in (derived / "Build" / "Intermediates.noindex").glob(pattern)
    ]
    return sorted(set(found))


def plural(one: str, other: str) -> dict:
    unit = lambda value: {"stringUnit": {"state": "translated", "value": value}}  # noqa: E731
    return {"en": {"variations": {"plural": {"one": unit(one), "other": unit(other)}}}}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--device", default=os.environ.get("HALO_SIM", "iPhone 17"))
    parser.add_argument("--derived-data", help="reuse a derived data folder (default: a temporary one)")
    args = parser.parse_args()
    derived = Path(args.derived_data or tempfile.mkdtemp(prefix="halo-strings-")).resolve()
    destination = f"platform=iOS Simulator,name={args.device}"
    common = ["-destination", destination, "-derivedDataPath", str(derived), "SWIFT_EMIT_LOC_STRINGS=YES", "build"]
    run(["xcodebuild", "-scheme", "HaloApple-Package", *common], IOS / "Packages" / "HaloApple")
    run(["xcodebuild", "-project", "Halo.xcodeproj", "-scheme", "Halo-Debug", *common], IOS)

    for target, catalog in catalogs():
        data = stringsdata(derived, target)
        if not data:
            sys.exit(f"no extracted strings found for {target}: did its build run?")
        # Every key comes from source, so an entry marked as hand-added is handed back to the sync: it then keeps it
        # (with its translations) when the source uses it and calls it stale when nothing does.
        document = json.loads(catalog.read_text())
        for entry in document.get("strings", {}).values():
            if entry.get("extractionState") == "manual":
                del entry["extractionState"]
        catalog.write_text(json.dumps(document, ensure_ascii=False))
        command = ["xcrun", "xcstringstool", "sync", str(catalog)]
        for path in data:
            command += ["--stringsdata", path]
        subprocess.run(command, check=True)
        document = json.loads(catalog.read_text())
        strings = document.get("strings", {})
        for key in [k for k, v in strings.items() if v.get("extractionState") == "stale"]:
            del strings[key]
        for key, entry in strings.items():
            localizations = entry.setdefault("localizations", {})
            if key in PLURALS:
                localizations["en"] = plural(*PLURALS[key])["en"]
            elif "stringSet" not in localizations.get("en", {}):
                # Every key gets an explicit English value: Xcode compiles no Localizable.strings for a catalog whose
                # only written values are plural forms, and iOS then ignores the plural forms too ("1 unread messages").
                value = localizations.get("en", {}).get("stringUnit", {}).get("value", key)
                localizations["en"] = {"stringUnit": {"state": "translated", "value": value}}
        catalog.write_text(json.dumps(document, indent=2, ensure_ascii=False, separators=(",", " : "), sort_keys=True) + "\n")
        print(f"{target}: {len(strings)} strings")


if __name__ == "__main__":
    main()
