#if canImport(SwiftUI)
import HaloDesignSystem
import SwiftUI

/// First-run setup checklist.
///
/// Guides a newly signed-in user through device verification and notifications priming.
/// Each step is skippable and completes automatically when satisfied elsewhere.
public struct FirstRunChecklistView: View {
    private let recovery: RecoveryViewModel
    private let notificationsEnabled: Bool
    private let onRequestNotifications: () async -> Void
    private let onFinish: () -> Void

    @State private var showingVerify = false
    @State private var showingNotifications = false
    @State private var skippedVerify = false
    @State private var skippedNotifications = false

    public init(
        recovery: RecoveryViewModel,
        notificationsEnabled: Bool,
        onRequestNotifications: @escaping () async -> Void,
        onFinish: @escaping () -> Void
    ) {
        self.recovery = recovery
        self.notificationsEnabled = notificationsEnabled
        self.onRequestNotifications = onRequestNotifications
        self.onFinish = onFinish
    }

    private var verifyDone: Bool {
        recovery.isVerified || (recovery.recoveryState != .unknown && !recovery.needsRecovery)
    }
    private var allDone: Bool { verifyDone && notificationsEnabled }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    stepRow(
                        title: String(localized: "Verify this device", bundle: .module),
                        detail: verifyDone ? String(localized: "Encrypted history is unlocked.", bundle: .module) : String(localized: "Read older encrypted messages and confirm your session.", bundle: .module),
                        isDone: verifyDone,
                        isSkipped: skippedVerify && !verifyDone,
                        actionTitle: String(localized: "Verify", bundle: .module)
                    ) {
                        showingVerify = true
                    }
                    stepRow(
                        title: String(localized: "Turn on notifications", bundle: .module),
                        detail: notificationsEnabled ? String(localized: "Alerts and badge updates are enabled.", bundle: .module) : String(localized: "Know when you have messages or mentions.", bundle: .module),
                        isDone: notificationsEnabled,
                        isSkipped: skippedNotifications && !notificationsEnabled,
                        actionTitle: String(localized: "Set up", bundle: .module)
                    ) {
                        showingNotifications = true
                    }
                } header: {
                    Text(allDone ? String(localized: "You're all set", bundle: .module) : String(localized: "Finish setting up Halo", bundle: .module))
                } footer: {
                    Text("You can always change these later in Settings.", bundle: .module)
                }

                Section {
                    Button {
                        onFinish()
                    } label: {
                        Text(allDone ? String(localized: "Start chatting", bundle: .module) : String(localized: "Continue to Chats", bundle: .module))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.haloPrimary)
                    .accessibilityIdentifier("finish-onboarding")
                }
            }
            .navigationTitle(String(localized: "Welcome to Halo", bundle: .module))
            .sheet(isPresented: $showingVerify, onDismiss: {
                if !verifyDone { skippedVerify = true }
            }) {
                RecoveryView(model: recovery)
            }
            .sheet(isPresented: $showingNotifications) {
                NotificationPrimingView(
                    onTurnOn: {
                        await onRequestNotifications()
                        showingNotifications = false
                    },
                    onNotNow: {
                        skippedNotifications = true
                        showingNotifications = false
                    }
                )
            }
        }
    }

    private func stepRow(
        title: String,
        detail: String,
        isDone: Bool,
        isSkipped: Bool,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: HaloSpacing.m) {
            Image(systemName: isDone ? "checkmark.circle.fill" : (isSkipped ? "minus.circle" : "circle"))
                .font(.title3)
                .foregroundStyle(isDone ? HaloColor.success : HaloColor.textSecondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(title).font(HaloTypography.bodyEmphasis)
                Text(detail).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            }
            Spacer(minLength: HaloSpacing.s)
            if !isDone {
                Button(actionTitle, action: action)
                    .buttonStyle(.haloSecondary(.small))
            }
        }
        .padding(.vertical, HaloSpacing.xxs)
    }
}
#endif
