import HaloApplication
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Settings → Security → App Lock (M20-15, D147): the switch (the device asks for Face ID, Touch ID or the passcode to turn it
/// on and off) and how long Halo may stay in the background before it asks again. The rows go inside the Security section.
struct AppLockSettingsRows: View {
    let appLock: AppLockCoordinator
    @State private var shown: Bool

    init(appLock: AppLockCoordinator) {
        self.appLock = appLock
        _shown = State(initialValue: appLock.isEnabled)
    }

    var body: some View {
        Group {
            Toggle(String(localized: "App Lock", bundle: .module), isOn: $shown)
                // The switch moves only after the device's check: it snaps back when the check is dismissed or fails.
                .disabled(appLock.isAuthenticating)
                .onChange(of: shown) { _, value in
                    guard value != appLock.isEnabled else { return }
                    Task {
                        await appLock.setEnabled(value)
                        shown = appLock.isEnabled
                    }
                }
                .onChange(of: appLock.isEnabled) { _, value in shown = value }
                .accessibilityIdentifier("app-lock-toggle")
            if appLock.isEnabled {
                Picker(
                    String(localized: "Lock after", bundle: .module),
                    selection: Binding(get: { appLock.delay }, set: { appLock.setDelay($0) })
                ) {
                    ForEach(AppLockDelay.allCases) { delay in Text(delay.title).tag(delay) }
                }
                .accessibilityIdentifier("app-lock-delay")
            }
            if let message = appLock.message {
                Text(message)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.danger)
                    .accessibilityIdentifier("app-lock-settings-message")
            }
            Text("Face ID, Touch ID or your passcode opens Halo. Widgets then show counts only, and sharing to Halo asks first. Notifications follow your iOS preview setting.", bundle: .module)
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
        }
        .onDisappear { appLock.clearMessage() }
    }
}
