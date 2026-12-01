#if canImport(UIKit)
import UIKit
import UniformTypeIdentifiers

/// Copies a secret (the recovery key) to the pasteboard so it doesn't linger or travel: the item stays on this device
/// (no Universal Clipboard to the person's other devices) and expires on its own (SECURITY §3, M18-12 finding F-02).
public enum SensitivePasteboard {
    /// How long a copied secret stays on the pasteboard.
    public static let lifetime: TimeInterval = 120

    /// The pasteboard options for a secret copied at `now`.
    static func options(now: Date, lifetime: TimeInterval = SensitivePasteboard.lifetime) -> [UIPasteboard.OptionsKey: Any] {
        [.localOnly: true, .expirationDate: now.addingTimeInterval(lifetime)]
    }

    @MainActor
    public static func copy(_ secret: String, to pasteboard: UIPasteboard = .general, now: Date = Date()) {
        pasteboard.setItems([[UTType.utf8PlainText.identifier: secret]], options: options(now: now))
    }
}
#endif
