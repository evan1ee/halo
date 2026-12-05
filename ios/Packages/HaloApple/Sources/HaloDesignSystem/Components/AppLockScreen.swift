import SwiftUI

/// What covers Halo while App Lock is on (M20-15, D147, builds on the app-switcher cover of D61 and D105).
public enum AppLockCover: Equatable, Sendable {
    /// Nothing: Halo is open.
    case none
    /// Halo is leaving the screen with App Lock on: the content is hidden in the app switcher's picture, with no icon (D105).
    case privacy
    /// The lock screen. `message` is one sentence about the last failed check, if any.
    case locked(message: String?, isAuthenticating: Bool)
}

/// The lock screen: it names nothing of the app's content (no chat names, no avatars), only that Halo is locked and the one
/// button that asks the device to check (M20-15, D147).
public struct AppLockScreen: View {
    private let title: String
    private let message: String?
    private let isAuthenticating: Bool
    private let onUnlock: () -> Void
    private let onClose: (() -> Void)?

    /// - Parameters:
    ///   - title: what is locked, e.g. "Halo is locked".
    ///   - onClose: the Share extension has no way back into the app, so it offers a Close button too.
    public init(
        title: String? = nil,
        message: String? = nil,
        isAuthenticating: Bool = false,
        onUnlock: @escaping () -> Void,
        onClose: (() -> Void)? = nil
    ) {
        self.title = title ?? String(localized: "Halo is locked", bundle: .module)
        self.message = message
        self.isAuthenticating = isAuthenticating
        self.onUnlock = onUnlock
        self.onClose = onClose
    }

    /// Whether Unlock is drawn: not while the device is checking (Face ID's own panel is on screen then).
    public static func showsUnlockButton(isAuthenticating: Bool) -> Bool { !isAuthenticating }

    public var body: some View {
        VStack(spacing: HaloSpacing.l) {
            Image(systemName: "lock.fill")
                .font(.largeTitle)
                .foregroundStyle(HaloColor.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(HaloTypography.title)
                .foregroundStyle(HaloColor.textPrimary)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.danger)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("app-lock-message")
            }
            Button(action: onUnlock) {
                Text("Unlock", bundle: .module)
                    .font(HaloTypography.bodyEmphasis)
                    .frame(minWidth: 160)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isAuthenticating)
            // While the system's Face ID panel is up the button would show as a grey pill behind it: it is hidden, keeping its
            // place so nothing moves when a failed check brings it back.
            .opacity(Self.showsUnlockButton(isAuthenticating: isAuthenticating) ? 1 : 0)
            .accessibilityHidden(!Self.showsUnlockButton(isAuthenticating: isAuthenticating))
            .accessibilityIdentifier("app-lock-unlock")
            if let onClose {
                Button(action: onClose) { Text("Close", bundle: .module) }
                    .accessibilityIdentifier("app-lock-close")
            }
        }
        .padding(HaloSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HaloColor.bgPrimary.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("app-lock-screen")
    }
}

#Preview("AppLockScreen — Light") {
    AppLockScreen(onUnlock: {})
}

#Preview("AppLockScreen — Dark, message") {
    AppLockScreen(message: "Couldn't confirm it's you. Try again.", onUnlock: {})
        .preferredColorScheme(.dark)
}

#Preview("AppLockScreen — AX5") {
    AppLockScreen(onUnlock: {}, onClose: {})
        .environment(\.dynamicTypeSize, .accessibility5)
}

#if canImport(UIKit)
import Observation
import UIKit

/// The state a window of the root view shows (not API for features).
@MainActor @Observable
final class AppLockWindowState {
    var cover: AppLockCover = .none
    var onUnlock: () -> Void = {}
}

private struct AppLockWindowContent: View {
    let state: AppLockWindowState
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        switch state.cover {
        case .none:
            Color.clear.allowsHitTesting(false)
        case .privacy:
            // The same cover as D61/D105: a light blur, or the plain background under Reduce Transparency; no icon.
            Group {
                if reduceTransparency { HaloColor.bgPrimary } else { Rectangle().fill(.ultraThinMaterial) }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .locked(let message, let isAuthenticating):
            AppLockScreen(message: message, isAuthenticating: isAuthenticating, onUnlock: state.onUnlock)
        }
    }
}

/// Shows App Lock's cover in a window of its own above everything in the app, sheets and menus included: a cover inside the
/// root view would leave an open sheet readable on top of it (M20-15, D147). It appears at once (the app switcher takes its
/// picture right after the phase change) and fades out when Halo opens (`HaloMotion`).
@MainActor
public final class AppLockWindowPresenter {
    private var window: UIWindow?
    private let state = AppLockWindowState()

    public init() {}

    /// Shows or removes the cover. `onUnlock` runs when the lock screen's button is tapped.
    public func show(_ cover: AppLockCover, reduceMotion: Bool, onUnlock: @escaping () -> Void) {
        state.onUnlock = onUnlock
        guard cover != .none else {
            guard let window, !window.isHidden else { return }
            window.isUserInteractionEnabled = false
            // Fade out, then hide: the window above the app must not linger as an invisible touch blocker.
            HaloMotion.animate(HaloMotion.gentle(reduceMotion: reduceMotion)) {
                self.state.cover = .none
            }
            let hide = { [weak self] in
                guard let self, self.state.cover == .none else { return }
                self.window?.isHidden = true
            }
            if reduceMotion { hide() } else { Task { try? await Task.sleep(for: .milliseconds(300)); hide() } }
            return
        }
        let window = window ?? makeWindow()
        guard let window else { return }
        if case .locked = cover, !state.cover.isLocked {
            // Anything typing behind the lock stops: the keyboard goes away with the focus.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
        state.cover = cover
        window.isUserInteractionEnabled = cover.isLocked
        window.rootViewController?.view.accessibilityViewIsModal = cover.isLocked
        window.isHidden = false
    }

    /// Builds the window ahead of time (hidden), so showing the cover when Halo leaves the screen takes no time.
    public func prepare() {
        guard window == nil, let window = makeWindow() else { return }
        window.isHidden = true
    }

    private func makeWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return nil }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.backgroundColor = .clear
        let host = UIHostingController(rootView: AppLockWindowContent(state: state))
        host.view.backgroundColor = .clear
        window.rootViewController = host
        self.window = window
        return window
    }
}

private extension AppLockCover {
    var isLocked: Bool {
        if case .locked = self { true } else { false }
    }
}
#endif
