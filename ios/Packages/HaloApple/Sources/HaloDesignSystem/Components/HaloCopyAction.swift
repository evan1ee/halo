import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Shared copy-to-clipboard feedback controller: copies (optionally via `SensitivePasteboard`), fires a success haptic,
/// announces confirmation to VoiceOver, and resets `isCopied` after 1.5 s.
@MainActor @Observable
public final class HaloCopyFeedback {
    public private(set) var isCopied = false
    public private(set) var triggerCount = 0
    private var resetTask: Task<Void, Never>?

    public init() {}

    public func copy(_ text: String, sensitive: Bool = false, announcement: String? = nil) {
        #if canImport(UIKit)
        if sensitive {
            SensitivePasteboard.copy(text)
        } else {
            UIPasteboard.general.string = text
        }
        #endif
        isCopied = true
        triggerCount += 1
        #if os(iOS)
        let message = announcement ?? String(localized: "Copied", bundle: .module)
        AccessibilityNotification.Announcement(message).post()
        #endif
        resetTask?.cancel()
        resetTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            self?.isCopied = false
        }
    }
}
