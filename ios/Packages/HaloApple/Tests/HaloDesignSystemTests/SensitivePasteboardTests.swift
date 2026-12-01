#if canImport(UIKit)
import Foundation
import Testing
import UIKit

@testable import HaloDesignSystem

/// A copied secret stays on this device and expires (SECURITY §3; M18-12 F-02: the recovery key used the plain general pasteboard).
@MainActor
struct SensitivePasteboardTests {
    @Test func optionsKeepTheItemLocalAndExpireIt() throws {
        let now = Date(timeIntervalSince1970: 1_000)
        let options = SensitivePasteboard.options(now: now)
        #expect(options[.localOnly] as? Bool == true)
        #expect(options[.expirationDate] as? Date == now.addingTimeInterval(SensitivePasteboard.lifetime))
        #expect(SensitivePasteboard.lifetime <= 300)
    }

    @Test func copyPutsTheTextOnThePasteboard() throws {
        let pasteboard = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: pasteboard.name) }
        SensitivePasteboard.copy("EsTc 1234", to: pasteboard)
        #expect(pasteboard.string == "EsTc 1234")
    }
}
#endif
