import Foundation

#if canImport(Darwin)
/// A user-facing string of this module, looked up in its String Catalog (AC-UX-10). Linux (CI only) has no String Catalogs and
/// renders the English source.
func coreString(_ value: String.LocalizationValue) -> String { String(localized: value, bundle: .module) }
#else
func coreString(_ value: String) -> String { value }
#endif
