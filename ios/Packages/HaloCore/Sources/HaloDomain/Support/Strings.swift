import Foundation

#if canImport(Darwin)
/// A user-facing string of this module, looked up in its String Catalog (AC-UX-10). Linux (CI only) has no String Catalogs and
/// renders the English source.
func coreString(_ value: String.LocalizationValue) -> String { String(localized: value, bundle: .module) }
/// A counted phrase: the catalog holds the plural forms of `other`; `one` is the English singular that Linux renders.
func coreCount(_ count: Int, one: String, _ other: String.LocalizationValue) -> String { coreString(other) }
#else
func coreString(_ value: String) -> String { value }
func coreCount(_ count: Int, one: String, _ other: String) -> String { count == 1 ? one : other }
#endif
