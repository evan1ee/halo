#!/usr/bin/env python3
"""Tests for check_localisation.py: each rule fails on a small tree built for it."""
from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_localisation as localisation  # noqa: E402

PACKAGE = "ios/Packages/HaloApple/Sources/FeatureDemo"


def english(*keys: str) -> dict:
    return {key: {"localizations": {"en": {"stringUnit": {"state": "translated", "value": key}}}} for key in keys}


class LocalisationTests(unittest.TestCase):
    def check(self, source: str, strings: dict | None = None, folder: str = PACKAGE) -> list[str]:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            target = root / folder
            target.mkdir(parents=True)
            (target / "View.swift").write_text(source)
            relative = "Resources/Localizable.xcstrings" if "Sources" in folder or folder.endswith("App") else "Localizable.xcstrings"
            catalog = target / relative
            catalog.parent.mkdir(exist_ok=True)
            catalog.write_text(json.dumps({"sourceLanguage": "en", "version": "1.0", "strings": strings or {}}))
            return localisation.check(root)

    def assertClean(self, violations: list[str]) -> None:
        self.assertEqual(violations, [])

    def assertViolation(self, violations: list[str], fragment: str) -> None:
        self.assertTrue(any(fragment in violation for violation in violations), violations)

    def test_text_without_the_module_bundle_fails_in_a_package(self) -> None:
        self.assertViolation(self.check('Text("Hello there")'), "unlocalised string")

    def test_looked_up_strings_pass(self) -> None:
        source = '''
        Text("Hello there", bundle: .module)
        Button(String(localized: "Done", bundle: .module)) {}
        '''
        self.assertClean(self.check(source, english("Hello there", "Done")))

    def test_a_plain_sentence_returned_by_a_view_model_fails(self) -> None:
        self.assertViolation(self.check('var message: String { "That didn\'t work." }'), "unlocalised string")

    def test_string_localized_without_the_module_bundle_fails(self) -> None:
        self.assertViolation(self.check('let a = String(localized: "Done")', english("Done")), "needs `bundle: .module`")

    def test_a_key_missing_from_the_catalog_fails(self) -> None:
        self.assertViolation(self.check('Text("Hello there", bundle: .module)'), "is not in FeatureDemo's catalog")

    def test_placeholders_match_the_catalog_specifiers(self) -> None:
        source = 'let a = String(localized: "\\(name) has \\(count) votes, 50% done", bundle: .module)'
        self.assertClean(self.check(source, english("%@ has %lld votes, 50%% done")))

    def test_a_key_nothing_uses_fails(self) -> None:
        self.assertViolation(self.check("let a = 1", english("Old words")), "is used nowhere")

    def test_a_counted_key_needs_plural_forms(self) -> None:
        source = 'let a = String(localized: "\\(n) votes", bundle: .module)'
        self.assertViolation(self.check(source, english("%lld votes")), "needs plural forms")

    def test_a_key_without_a_written_english_value_fails(self) -> None:
        self.assertViolation(self.check('Text("Hi there", bundle: .module)', {"Hi there": {}}), "has no English value")

    def test_both_branches_of_a_ternary_must_be_looked_up(self) -> None:
        source = 'let a = locked ? String(localized: "locked", bundle: .module) : "open"'
        self.assertViolation(self.check(source, english("locked")), "unlocalised string \"open\"")

    def test_exemption_needs_a_reason(self) -> None:
        self.assertClean(self.check('let body = "Poll ended."  // l10n:exempt: message body sent to others'))
        self.assertClean(self.check('// l10n:exempt: message body\nlet body = "Poll ended."'))
        self.assertViolation(self.check('let body = "Poll ended."  // l10n:exempt'), "unlocalised string")

    def test_identifiers_logs_and_previews_are_not_user_facing(self) -> None:
        source = '''
        view.accessibilityIdentifier("room list row")
        HaloLog.sync.info("sync round finished")
        Image(systemName: "bell.slash")
        let key = "halo.composer.height"
        #Preview("Row in dark mode") { Text("Sample text") }
        '''
        self.assertClean(self.check(source))

    def test_the_app_may_pass_literals_to_swiftui_but_not_return_them(self) -> None:
        self.assertClean(self.check('Text("Settings")', english("Settings"), folder="ios/App"))
        self.assertViolation(self.check('var title: String { "Settings" }', folder="ios/App"), "unlocalised string")

    def test_a_title_made_from_a_code_name_fails(self) -> None:
        self.assertViolation(self.check("var title: String { rawValue.capitalized }"), "made from a code name")

    def test_the_project_must_let_xcode_extract_strings(self) -> None:
        """Without it an Xcode build marks every app and extension string stale and empties AppShortcuts.xcstrings."""
        for settings, clean in (("", False), ("settings:\n  base:\n    SWIFT_EMIT_LOC_STRINGS: YES\n", True)):
            with tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                (root / "ios").mkdir()
                (root / "ios" / "project.yml").write_text(f"name: Halo\n{settings}targets:\n  Halo:\n    type: application\n")
                violations = localisation.check(root)
            if clean:
                self.assertClean(violations)
            else:
                self.assertViolation(violations, "SWIFT_EMIT_LOC_STRINGS")

    def test_words_chosen_by_error_case_belong_in_the_shared_copy(self) -> None:
        """DESIGN_SYSTEM §12, M21-7: `HaloErrorCopy` is the only place that turns a `HaloError` into a sentence."""
        strings = english("You appear to be offline.", "It failed.")
        switch = 'switch error {\ncase .network: String(localized: "You appear to be offline.", bundle: .module)\n}'
        self.assertViolation(self.check(switch, strings), "HaloErrorCopy")
        ternary = '''message = error == .network(retryable: true)
            ? String(localized: "You appear to be offline.", bundle: .module)
            : String(localized: "It failed.", bundle: .module)'''
        self.assertViolation(self.check(ternary, strings), "HaloErrorCopy")
        assigned = 'case .forbidden: message = String(localized: "It failed.", bundle: .module)'
        self.assertViolation(self.check(assigned, english("It failed.")), "HaloErrorCopy")
        other = 'case .captureError: String(localized: "It failed.", bundle: .module)'
        self.assertClean(self.check(other, english("It failed.")))

    def test_the_shared_copy_may_choose_words_by_error_case(self) -> None:
        folder = "ios/Packages/HaloCore/Sources/HaloDomain"
        source = 'switch error {\ncase .network: coreString("It failed.")\n}'
        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / folder / "Errors"
            target.mkdir(parents=True)
            (target / "HaloErrorCopy+Activities.swift").write_text(source)
            catalog = target.parent / "Resources" / "Localizable.xcstrings"
            catalog.parent.mkdir()
            catalog.write_text(json.dumps({"sourceLanguage": "en", "version": "1.0", "strings": english("It failed.")}))
            self.assertClean(localisation.check(Path(directory)))

    def test_an_error_code_never_goes_into_a_message(self) -> None:
        source = 'let a = String(localized: "Something went wrong (\\(error.code)).", bundle: .module)'
        self.assertViolation(self.check(source, english("Something went wrong (%@).")), "error code")

    def test_core_packages_use_their_helper(self) -> None:
        folder = "ios/Packages/HaloCore/Sources/HaloDomain"
        source = 'let a = coreString("Cancelled."); let b = coreCount(n, one: "1 hour", "\\(n) hours")'
        strings = english("Cancelled.") | {"%lld hours": {"localizations": {"en": {"variations": {"plural": {}}}}}}
        self.assertClean(self.check(source, strings, folder=folder))


if __name__ == "__main__":
    unittest.main()
