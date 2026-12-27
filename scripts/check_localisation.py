#!/usr/bin/env python3
"""Every user-facing string comes from a String Catalog.

Reads the Swift sources, so it runs anywhere Python does. It fails when:

1. a literal that a person could read isn't looked up: in a package module that means `Text("…", bundle: .module)`,
   `String(localized: "…", bundle: .module)` or, in HaloCore, `coreString("…")` / `coreCount(…)`; the app and its extensions
   may also pass literals straight to SwiftUI and App Intents, which look them up in the main bundle;
2. a looked-up string is missing from its module's `Localizable.xcstrings` (run `scripts/sync-strings.py`);
3. a catalog holds a key nothing uses any more, or one without a written English value;
4. a counted string listed in PLURALS has no plural forms;
5. a title is made from a code name (`rawValue.capitalized`);
6. an Info.plist permission text differs from `InfoPlist.xcstrings`;
7. `ios/project.yml` doesn't turn on `SWIFT_EMIT_LOC_STRINGS`: Xcode would then see no strings in the app and its
   extensions, mark their catalog entries stale on every build and empty `AppShortcuts.xcstrings`;
8. a message is chosen by `HaloError` case outside `HaloErrorCopy`, or shows an error code (DESIGN_SYSTEM §12, M21-7).

A literal that is deliberately not translated (message content sent to others, identifiers, logs the check can't recognise)
carries `// l10n:exempt: <reason>` on its line or the line above.

Usage: scripts/check_localisation.py [repository root]. Exit code 0 = clean, 1 = violations (printed).
"""
from __future__ import annotations

import json
import plistlib
import re
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# key → (English "one" form, English "other" form). `scripts/sync-strings.py` writes these into the catalogs.
PLURALS: dict[str, tuple[str, str]] = {
    "%lld open to-dos": ("%lld open to-do", "%lld open to-dos"),
    "%lld open expenses": ("%lld open expense", "%lld open expenses"),
    "%lld open polls": ("%lld open poll", "%lld open polls"),
    "%lld open cards": ("%lld open card", "%lld open cards"),
    "%lld badges to answer": ("%lld badge to answer", "%lld badges to answer"),
    "%lld badges held here": ("%lld badge held here", "%lld badges held here"),
    "%lld people voted": ("%lld person voted", "%lld people voted"),
    "%lld Pinned Messages": ("%lld Pinned Message", "%lld Pinned Messages"),
    "%lld cards waiting for you": ("%lld card waiting for you", "%lld cards waiting for you"),
    "%lld characters": ("%lld character", "%lld characters"),
    "%lld characters, too long": ("%lld character, too long", "%lld characters, too long"),
    "%lld chats": ("%lld chat", "%lld chats"),
    "%lld devices": ("%lld device", "%lld devices"),
    "%lld hours": ("%lld hour", "%lld hours"),
    "%lld invitations": ("%lld invitation", "%lld invitations"),
    "%lld ignored events": ("%lld ignored event", "%lld ignored events"),
    "%lld members": ("%lld member", "%lld members"),
    "%lld mentions": ("%lld mention", "%lld mentions"),
    "%lld things for today": ("%lld thing for today", "%lld things for today"),
    "%lld messages can't be searched: their keys aren't on this device.": (
        "%lld message can't be searched: its key isn't on this device.",
        "%lld messages can't be searched: their keys aren't on this device.",
    ),
    "%lld minutes": ("%lld minute", "%lld minutes"),
    "%lld new messages, jump to bottom": ("%lld new message, jump to bottom", "%lld new messages, jump to bottom"),
    "%lld packs you added are unavailable.": ("%lld pack you added is unavailable.", "%lld packs you added are unavailable."),
    "%lld replies": ("%lld reply", "%lld replies"),
    "%lld scheduled messages": ("%lld scheduled message", "%lld scheduled messages"),
    "%lld scheduled messages not sent": ("%lld scheduled message not sent", "%lld scheduled messages not sent"),
    "%lld scheduled messages will be cancelled. If your server can't be reached now, it will still send them.": (
        "%lld scheduled message will be cancelled. If your server can't be reached now, it will still send it.",
        "%lld scheduled messages will be cancelled. If your server can't be reached now, it will still send them.",
    ),
    "%lld seconds": ("%lld second", "%lld seconds"),
    "%lld stickers": ("%lld sticker", "%lld stickers"),
    "%lld unavailable packs": ("%lld unavailable pack", "%lld unavailable packs"),
    "%lld unread messages": ("%lld unread message", "%lld unread messages"),
    "%lld votes": ("%lld vote", "%lld votes"),
    "Read by %lld people": ("Read by %lld person", "Read by %lld people"),
}

# Folders under ios/ whose strings are looked up in the main bundle of that target (SwiftUI and App Intents do it themselves).
BUNDLE_TARGETS = {
    "App": ("Halo", "App/Resources/Localizable.xcstrings"),
    "NotificationService": ("HaloNotificationService", "NotificationService/Localizable.xcstrings"),
    "ShareExtension": ("HaloShareExtension", "ShareExtension/Localizable.xcstrings"),
    "WidgetExtension": ("HaloWidgetExtension", "WidgetExtension/Localizable.xcstrings"),
}
# Package targets that never show text to a person: test support.
UNCHECKED_TARGETS = {"HaloTestSupport"}

# Calls whose string arguments are never read by a person.
TECHNICAL_CALLS = re.compile(
    r"(?:^|\.)(?:accessibilityIdentifier|Image|Color|appendingPathComponent|object|keyboardShortcut|URL|HaloLog|Logger|log\w*|"
    r"debug|info|notice|warning|error|fault|precondition|assert|assertionFailure|fatalError|preconditionFailure|NSPredicate|"
    r"hasPrefix|hasSuffix|contains|range|replacingOccurrences|NSRegularExpression|OSSignposter|beginInterval|endInterval|"
    r"emitEvent|internal|invalidInput|setValue|forHTTPHeaderField|LocalizedStringResource\.BundleDescription)$|^@AppStorage$|"
    r"^UserDefaults"
)
TECHNICAL_LABELS = {
    "systemImage", "systemName", "icon", "symbol", "fallbackSymbol", "identifier", "id", "idPrefix", "forKey", "key", "verbatim",
    "specifier", "separator", "subsystem", "category", "code", "sql", "forResource", "withExtension", "forInfoDictionaryKey",
    "holderName", "mimeType", "systemImageName", "filename", "defaultName", "fallback", "suiteName", "named", "previewIdentifier",
}
# SwiftUI and App Intents calls that take a localised key or resource: enough on their own in the app and its extensions.
LOCALISING_CALLS = re.compile(
    r"(?:^|\.)(?:Text|Button|Label|TextField|SecureField|Section|Toggle|Picker|Menu|NavigationLink|DisclosureGroup|"
    r"LabeledContent|ContentUnavailableView|ProgressView|Link|Stepper|ShareLink|alert|confirmationDialog|navigationTitle|"
    r"accessibilityLabel|accessibilityHint|accessibilityValue|searchable|configurationDisplayName|description|help|"
    r"IntentDescription|TypeDisplayRepresentation|DisplayRepresentation|AppShortcut|Summary|IntentDialog|result|"
    r"LocalizedStringResource|Gauge)$|^@Parameter$|^@Property$"
)
RESOURCE_TYPES = re.compile(r":\s*(?:LocalizedStringResource|LocalizedStringKey|IntentDescription)\b")
UI_CALLS = LOCALISING_CALLS
PROSE = re.compile(r"[A-Za-z][,.:;!?…’']? +[A-Za-z]")
WORD = re.compile(r"^[^A-Za-z]*[A-Z][a-z]+[.…?!:]?\s*$")
TECHNICAL_TEXT = re.compile(r"=|://|<|\\\"|^[a-z]+[-:._]|/|^\x00?[.\-]|\b(?:SELECT|INSERT|UPDATE|DELETE|CREATE|ALTER|DROP|PRAGMA|WHERE|VALUES)\b")
DERIVED_TITLE = re.compile(r"rawValue\.(?:localizedC|c)apitalized\b")
_ERROR_CASE = r"\.(?:network|unauthorized|forbidden|notFound|crypto|invalidInput|unsupported|storage|cancelled|internal)\b"
_LOOKUP = r"(?:String\(localized:|coreString\()"
# `case .network: String(localized: …` (also returned or assigned), and `error == .network(…) ? String(localized: …`.
WORDS_BY_ERROR_CASE = re.compile(
    rf"(?:\bcase\s+{_ERROR_CASE}[^:\n]*:\s*(?:return\s+)?(?:\w+\s*=\s*)?{_LOOKUP})|"
    rf"(?:==\s*{_ERROR_CASE}(?:\([^()\n]*\))?\s*\?\s*{_LOOKUP})")
ERROR_CODE = re.compile(r"\\\((?:\w+\.)?code\)")  # an interpolated `\(code)` or `\(error.code)`
SHARED_ERROR_COPY = "HaloErrorCopy"
EXEMPT = re.compile(r"//\s*l10n:exempt:\s*\S")
SPECIFIER = re.compile(r"%(?:\d+\$)?(?:\.\d+)?(?:lld|llu|ld|lu|lf|d|u|f|@|arg)|\$\{\w+\}")  # and App Intents' ${parameter}


def normalised(key: str) -> str:
    """A key with every placeholder as "\x00", so a source literal and its catalog key compare equal."""
    return SPECIFIER.sub("\x00", key).replace("%%", "%")
STRING_START = re.compile(r'(#*)("""|")')
IDENTIFIER = re.compile(r"[A-Za-z_#@.][A-Za-z0-9_.]*")


@dataclass(frozen=True)
class Literal:
    line: int
    text: str  # interpolations are "\x00"; escapes are as written
    raw: bool
    frames: tuple[tuple[str, str, str], ...]  # (bracket, callee, argument label), outermost first
    start: int
    end: int

    @property
    def callee(self) -> str:
        return self.frames[-1][1] if self.frames and self.frames[-1][0] == "(" else ""

    @property
    def label(self) -> str:
        return self.frames[-1][2] if self.frames and self.frames[-1][0] == "(" else ""

    @property
    def key(self) -> str:
        """The catalog key this literal produces, with every placeholder as "\\x00"."""
        text = self.text
        if text.startswith("\n"):  # a multi-line literal: drop the first newline and the closing line's indentation
            lines = text[1:].split("\n")
            indent = len(lines[-1]) - len(lines[-1].lstrip(" "))
            text = "\n".join(line[indent:] for line in lines[:-1]).replace("\\\n", "")
        if self.raw:
            return text
        simple = {"n": "\n", "t": "\t", '"': '"', "'": "'", "\\": "\\", "0": "\0"}
        text = re.sub(r"\\u\{([0-9A-Fa-f]+)\}", lambda m: chr(int(m.group(1), 16)), text)
        return re.sub(r"\\(.)", lambda m: simple.get(m.group(1), m.group(0)), text)


def literals(source: str) -> list[Literal]:
    """Every string literal outside comments, with the calls around it; literals inside interpolations included."""
    out: list[Literal] = []
    stack: list[list[str]] = []
    length = len(source)

    def string(at: int, line: int, hashes: int, multi: bool) -> tuple[int, int, str]:
        quote = ('"""' if multi else '"') + "#" * hashes
        escape = "\\" + "#" * hashes
        parts: list[str] = []
        while at < length:
            if source.startswith(quote, at):
                return at + len(quote), line, "".join(parts)
            if source.startswith(escape + "(", at):
                at += len(escape) + 1
                depth = 1
                parts.append("\x00")
                while at < length and depth:
                    nested = STRING_START.match(source, at)
                    if nested:
                        begin, first = at, line
                        at, line, text = string(nested.end(), line, len(nested.group(1)), nested.group(2) == '"""')
                        frames = tuple(tuple(f) for f in stack) + (("(", "interpolation", ""),)
                        out.append(Literal(first, text, bool(nested.group(1)), frames, begin, at))
                        continue
                    depth += {"(": 1, ")": -1}.get(source[at], 0)
                    line += source[at] == "\n"
                    at += 1
                continue
            if source.startswith(escape, at):
                parts.append(source[at : at + len(escape) + 1])
                line += source[at + len(escape) : at + len(escape) + 1] == "\n"
                at += len(escape) + 1
                continue
            line += source[at] == "\n"
            parts.append(source[at])
            at += 1
        return at, line, "".join(parts)

    at, line, previous = 0, 1, ""
    while at < length:
        char = source[at]
        if char == "\n":
            line += 1
            at += 1
            continue
        if source.startswith("//", at):
            end = source.find("\n", at)
            at = length if end < 0 else end
            continue
        if source.startswith("/*", at):
            depth, at = 1, at + 2
            while at < length and depth:
                if source.startswith("/*", at):
                    depth, at = depth + 1, at + 2
                elif source.startswith("*/", at):
                    depth, at = depth - 1, at + 2
                else:
                    line += source[at] == "\n"
                    at += 1
            continue
        opening = STRING_START.match(source, at)
        if opening:
            begin, first = at, line
            at, line, text = string(opening.end(), line, len(opening.group(1)), opening.group(2) == '"""')
            out.append(Literal(first, text, bool(opening.group(1)), tuple(tuple(f) for f in stack), begin, at))
            previous = ""
            continue
        if char in "([{":
            stack.append([char, previous, ""])
            previous = ""
            at += 1
            continue
        if char in ")]}":
            frame = stack.pop() if stack else ["", "", ""]
            previous = "#Preview" if char == ")" and frame[1].startswith("#Preview") else ""
            at += 1
            continue
        if char == "," and stack:
            stack[-1][2] = ""
            previous = ""
            at += 1
            continue
        word = IDENTIFIER.match(source, at)
        if word:
            name = word.group(0)
            after = word.end()
            while after < length and source[after] in " \t":
                after += 1
            if after < length and source[after] == ":" and stack and stack[-1][0] == "(":
                stack[-1][2] = name
                previous = ""
                at = after + 1
                continue
            if not (previous == "#Preview" and name.startswith(".")):
                previous = name
            at = word.end()
            continue
        if char not in " \t?!":
            previous = ""
        at += 1
    return out


def is_looked_up(literal: Literal, source: str) -> bool:
    """The literal goes through an explicit catalog lookup."""
    before = source[: literal.start].rstrip()
    after = source[literal.end :].lstrip()
    if before.endswith(("String(localized:", "coreString(", "LocalizedStringResource(")):
        return True
    if after.startswith(", bundle: .module") and before.endswith("Text("):
        return True
    # coreCount(count, one: "…", "…"): both forms
    return literal.callee == "coreCount"


def reads_like_text(literal: Literal) -> bool:
    plain = literal.text.replace("\x00", " ")
    if not re.search(r"[A-Za-z]{2,}", plain):
        return False
    if literal.callee and UI_CALLS.search(literal.callee) and literal.callee not in {"result"}:
        return True
    if PROSE.search(plain) and not re.search(r"\b(?:SELECT|INSERT|UPDATE|DELETE|CREATE|ALTER|DROP|PRAGMA|WHERE|VALUES)\b", plain):
        return True
    if WORD.match(plain.strip()):
        return True
    if TECHNICAL_TEXT.search(literal.text):
        return False
    return " " in plain.strip() or "…" in plain


def preceding_line(source: str, line: int) -> tuple[str, str]:
    lines = source.split("\n")
    return lines[line - 1], lines[line - 2] if line > 1 else ""


def check_module(name: str, folder: Path, catalog: Path, main_bundle: bool, violations: list[str], root: Path) -> None:
    keys: dict[str, dict] = {}
    if catalog.is_file():
        keys = json.loads(catalog.read_text()).get("strings", {})
    known = {normalised(key): key for key in keys}
    seen: set[str] = set()
    for path in sorted(folder.rglob("*.swift")):
        source = path.read_text()
        lines = source.split("\n")
        where = path.relative_to(root)
        for number, text in enumerate(lines, start=1):
            if DERIVED_TITLE.search(text):
                violations.append(f"{where}:{number}: a title made from a code name can't be translated; look each one up")
        if not path.name.startswith(SHARED_ERROR_COPY):
            for match in WORDS_BY_ERROR_CASE.finditer(source):
                number = source.count("\n", 0, match.start()) + 1
                violations.append(f"{where}:{number}: words chosen by error case belong in HaloErrorCopy")
            for number, text in enumerate(lines, start=1):
                if ERROR_CODE.search(text) and re.search(_LOOKUP, text):
                    violations.append(f"{where}:{number}: an error code in a message; log it instead")
        for literal in literals(source):
            seen.add(normalised(literal.key))
            if any(frame[1].startswith("#Preview") for frame in literal.frames):
                continue
            here = lines[literal.line - 1]
            above = lines[literal.line - 2] if literal.line > 1 else ""
            if EXEMPT.search(here) or EXEMPT.search(above):
                continue
            if any(frame[2] == "phrases" for frame in literal.frames):
                continue  # App Shortcut phrases have their own table, AppShortcuts.xcstrings, written by the compiler's extraction
            looked_up = is_looked_up(literal, source)
            if main_bundle:
                resource = bool(literal.callee and LOCALISING_CALLS.search(literal.callee)) or bool(RESOURCE_TYPES.search(here))
                looked_up = looked_up or (resource and literal.label not in TECHNICAL_LABELS)
            if looked_up:
                before = source[: literal.start].rstrip()
                tail = source[literal.end : literal.end + 200]
                if not main_bundle and before.endswith("String(localized:") and "bundle: .module" not in tail:
                    violations.append(f"{where}:{literal.line}: String(localized:) in a package needs `bundle: .module`")
                if re.search(r"[A-Za-z]", literal.key.replace("\x00", "")) and normalised(literal.key) not in known:
                    if not (literal.callee == "coreCount" and literal.label == "one"):
                        violations.append(
                            f"{where}:{literal.line}: \"{literal.key.replace(chr(0), '…')}\" is not in {name}'s catalog "
                            "(run scripts/sync-strings.py)")
                continue
            if literal.callee and TECHNICAL_CALLS.search(literal.callee):
                continue
            if literal.label in TECHNICAL_LABELS:
                continue
            branch = source[: literal.start].rstrip().endswith(("?", ":")) and \
                ("String(localized:" in here or "coreString(" in here) and re.search(r"[A-Za-z]{2,}", literal.text)
            if reads_like_text(literal) or branch:
                violations.append(
                    f"{where}:{literal.line}: unlocalised string \"{literal.text.replace(chr(0), '…')[:60]}\" "
                    "(look it up, or mark it `// l10n:exempt: <reason>`)")
    for shape, key in known.items():
        if shape not in seen:
            violations.append(f"{catalog.relative_to(root)}: \"{key}\" is used nowhere (run scripts/sync-strings.py)")
    for key, entry in keys.items():
        english = entry.get("localizations", {}).get("en", {})
        if key in PLURALS:
            if "plural" not in english.get("variations", {}):
                violations.append(f"{catalog.relative_to(root)}: \"{key}\" needs plural forms (run scripts/sync-strings.py)")
        elif english.get("stringUnit", {}).get("state") != "translated":
            # Without written values Xcode compiles no Localizable.strings, and iOS then ignores the plural forms too.
            violations.append(f"{catalog.relative_to(root)}: \"{key}\" has no English value (run scripts/sync-strings.py)")


def modules(root: Path = ROOT) -> list[tuple[str, Path, Path, bool]]:
    """(target name, source folder, catalog path, looks up in the main bundle)."""
    ios = root / "ios"
    found = []
    for package in sorted((ios / "Packages").glob("*")):
        for folder in sorted((package / "Sources").glob("*")):
            if folder.is_dir() and folder.name not in UNCHECKED_TARGETS:
                found.append((folder.name, folder, folder / "Resources" / "Localizable.xcstrings", False))
    for folder, (target, catalog) in BUNDLE_TARGETS.items():
        if (ios / folder).is_dir():
            found.append((target, ios / folder, ios / catalog, True))
    return found


def catalogs(root: Path = ROOT) -> list[tuple[str, Path]]:
    """(target name, catalog) for every catalog the compiler's extraction fills."""
    found = [(name, catalog) for name, _, catalog, _ in modules(root) if catalog.is_file()]
    shortcuts = root / "ios" / "App" / "Resources" / "AppShortcuts.xcstrings"
    return found + ([("Halo", shortcuts)] if shortcuts.is_file() else [])


def check_usage_descriptions(root: Path, violations: list[str]) -> None:
    """The permission prompts' texts live in Info.plist; InfoPlist.xcstrings must offer the same English for translation."""
    targets = [
        (root / "ios" / "App" / "Support", "Info*.plist", root / "ios" / "App" / "Resources" / "InfoPlist.xcstrings"),
        (root / "ios" / "ShareExtension", "Info*.plist", root / "ios" / "ShareExtension" / "InfoPlist.xcstrings"),
    ]
    for folder, pattern, catalog in targets:
        strings = json.loads(catalog.read_text()).get("strings", {}) if catalog.is_file() else {}
        for plist in sorted(folder.glob(pattern)):
            for key, value in plistlib.loads(plist.read_bytes()).items():
                if not key.endswith("UsageDescription"):
                    continue
                english = strings.get(key, {}).get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value")
                if english != value:
                    violations.append(f"{plist.relative_to(root)}: {key} differs from {catalog.name} (add the same English there)")


def check_project_extracts_strings(root: Path, violations: list[str]) -> None:
    project = root / "ios" / "project.yml"
    if not project.is_file():
        return
    block = re.search(r"^settings:\n((?:[ \t]+.*\n)+)", project.read_text(), flags=re.M)
    if not block or not re.search(r"^[ \t]+SWIFT_EMIT_LOC_STRINGS:[ \t]*YES[ \t]*$", block.group(1), flags=re.M):
        violations.append("ios/project.yml: the project-level settings need `SWIFT_EMIT_LOC_STRINGS: YES` "
                          "(or an Xcode build marks catalog entries stale)")


def check(root: Path) -> list[str]:
    violations: list[str] = []
    for name, folder, catalog, main_bundle in modules(root):
        check_module(name, folder, catalog, main_bundle, violations, root)
    check_usage_descriptions(root, violations)
    check_project_extracts_strings(root, violations)
    return violations


def main() -> int:
    root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else ROOT
    violations = check(root)
    for violation in violations:
        print(violation)
    print(f"localisation: {len(violations)} violation(s)" if violations else "localisation: all strings come from catalogs")
    return 1 if violations else 0


if __name__ == "__main__":
    sys.exit(main())
