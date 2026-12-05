#if canImport(AuthenticationServices)
import AuthenticationServices
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Presents an OIDC / OAuth 2.0 authorization URL in `ASWebAuthenticationSession` and returns the redirect callback URL
/// (or `nil` if the user cancels) (AUTHENTICATION FR-3).
@MainActor
public final class WebAuthSessionPresenter: NSObject {
    private var activeSession: ASWebAuthenticationSession?
    private var activeProvider: AnchorProvider?

    public override init() { super.init() }

    public func authenticate(url: URL, callbackScheme: String) async -> URL? {
        // The sheet needs a window to sit on; with no window scene (nothing on screen) there is nothing to sign in from.
        guard let anchor = Self.currentAnchor() else { return nil }
        return await withCheckedContinuation { continuation in
            let provider = AnchorProvider(fallbackAnchor: anchor)
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: callbackScheme
            ) { [weak self] callbackURL, _ in
                Task { @MainActor in
                    self?.activeSession = nil
                    self?.activeProvider = nil
                    continuation.resume(returning: callbackURL)
                }
            }
            session.presentationContextProvider = provider
            session.prefersEphemeralWebBrowserSession = false
            activeSession = session
            activeProvider = provider
            if !session.start() {
                activeSession = nil
                activeProvider = nil
                continuation.resume(returning: nil)
            }
        }
    }

    /// The key window of a connected scene, else a new window on the first scene (`UIWindow.init()` is deprecated in iOS 26).
    fileprivate static func currentAnchor() -> ASPresentationAnchor? {
        #if canImport(UIKit)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let window = scenes.lazy.compactMap(\.keyWindow).first { return window }
        return scenes.first.map { ASPresentationAnchor(windowScene: $0) }
        #else
        return ASPresentationAnchor()
        #endif
    }
}

/// Holds the non-optional anchor captured when `authenticate` starts so `presentationAnchor(for:)` never falls back to the
/// deprecated `UIWindow.init()`.
@MainActor
private final class AnchorProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let fallbackAnchor: ASPresentationAnchor

    init(fallbackAnchor: ASPresentationAnchor) {
        self.fallbackAnchor = fallbackAnchor
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        WebAuthSessionPresenter.currentAnchor() ?? fallbackAnchor
    }
}
#endif
