#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A banner shown above the room list while the device is unverified or has an incoming verification request;
/// tapping it presents `RecoveryView`.
/// The composition root must call `RecoveryViewModel.start()`: a hidden banner is an empty view and runs no `.task`.
public struct RecoveryBanner: View {
    private let model: RecoveryViewModel
    @State private var isPresented = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: RecoveryViewModel) { self.model = model }

    private var hasIncomingRequest: Bool {
        if case .incomingRequest = model.verificationPhase { return true }
        return false
    }

    public var body: some View {
        Group {
            if model.needsRecovery || hasIncomingRequest {
                Button {
                    isPresented = true
                } label: {
                    HaloBanner(
                        tone: .warning,
                        icon: "lock.shield",
                        message: hasIncomingRequest
                            ? String(localized: "Verification request from another device", bundle: .module)
                            : String(localized: "Verify this device to read older encrypted messages", bundle: .module)
                    )
                }
                .buttonStyle(.plain)
                .transition(HaloMotion.slide(from: .top, reduceMotion: reduceMotion))
                .accessibilityIdentifier("recovery-banner")
            }
        }
        // It appears once the account's state is known, a moment after launch: slide it in rather than jump the list.
        .animation(HaloMotion.gentle(reduceMotion: reduceMotion), value: model.needsRecovery)
        .sheet(isPresented: $isPresented) { RecoveryView(model: model) }
        .onChange(of: model.isVerified) { _, verified in if verified { isPresented = false } }
        .onChange(of: hasIncomingRequest) { _, incoming in if incoming { isPresented = true } }
    }
}

public struct RecoveryView: View {
    @Bindable private var model: RecoveryViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var keyFocused: Bool
    @State private var showingKey = false

    public init(model: RecoveryViewModel) { self.model = model }

    private var canSubmit: Bool { !model.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public var body: some View {
        ScrollView {
            VStack(spacing: HaloSpacing.l) {
                Image(systemName: "lock.shield").font(HaloTypography.largeTitle).imageScale(.large).foregroundStyle(HaloColor.accent)
                    .accessibilityHidden(true)

                switch model.verificationPhase {
                case .idle:
                    idleContent
                case .incomingRequest(let request):
                    incomingRequestContent(request)
                case .waitingForOtherDevice:
                    waitingContent(
                        title: String(localized: "Waiting for your other device…", bundle: .module),
                        subtitle: String(localized: "Accept the verification prompt on your other signed-in session.", bundle: .module))
                case .startingSAS:
                    waitingContent(
                        title: String(localized: "Starting emoji comparison…", bundle: .module),
                        subtitle: String(localized: "Generating matching security emojis with your other device.", bundle: .module))
                case .comparingEmojis(let emojis):
                    comparingEmojisContent(emojis)
                case .comparingDecimals(let decimals):
                    comparingDecimalsContent(decimals)
                case .waitingForPartnerConfirmation:
                    waitingContent(
                        title: String(localized: "Waiting for the other device…", bundle: .module),
                        subtitle: String(localized: "Confirm that the emojis match on your other device as well.", bundle: .module))
                case .verified:
                    verifiedContent
                case .cancelled(let reason):
                    statusNoticeContent(
                        title: String(localized: "Verification cancelled", bundle: .module),
                        detail: reason ?? String(localized: "The verification request was cancelled.", bundle: .module),
                        buttonTitle: String(localized: "Back", bundle: .module))
                case .failed:
                    statusNoticeContent(
                        title: String(localized: "Verification couldn't complete", bundle: .module),
                        detail: String(localized: "Try again with your other device or use your recovery key.", bundle: .module),
                        buttonTitle: String(localized: "Try again", bundle: .module))
                }
            }
            .padding(.horizontal, HaloSpacing.xl)
            .padding(.top, HaloSpacing.xl)
            .padding(.bottom, HaloSpacing.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .onDisappear { model.key = "" }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .haloFeedback(.success, trigger: model.isVerified)
    }

    @ViewBuilder
    private var idleContent: some View {
        Text("Verify this device", bundle: .module).font(HaloTypography.title3)
        Text("Compare emojis with another signed-in device or enter your recovery key to unlock encrypted history.", bundle: .module)
            .font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)

        Button {
            Task { await model.requestDeviceVerification() }
        } label: {
            Label(String(localized: "Verify with another device", bundle: .module), systemImage: "iphone.gen3.radiowaves.left.and.right")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.haloSecondary)
        .accessibilityIdentifier("verify-other-device")

        Divider().padding(.vertical, HaloSpacing.xs)

        HStack(spacing: HaloSpacing.xs) {
            Group {
                if showingKey {
                    TextField(String(localized: "Recovery key", bundle: .module), text: $model.key)
                } else {
                    SecureField(String(localized: "Recovery key", bundle: .module), text: $model.key)
                }
            }
            .font(HaloTypography.code)
            .focused($keyFocused)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .submitLabel(.go).onSubmit { if canSubmit { Task { await model.submit() } } }
            Button {
                showingKey.toggle()
            } label: {
                Image(systemName: showingKey ? "eye.slash" : "eye")
                    .foregroundStyle(HaloColor.textSecondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.haloPress)
            .accessibilityLabel(showingKey ? String(localized: "Hide recovery key", bundle: .module) : String(localized: "Show recovery key", bundle: .module))
        }
        .padding(.leading, HaloSpacing.m)
        .padding(.trailing, HaloSpacing.xs)
        .padding(.vertical, HaloSpacing.xxs)
        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
        .haloContrastBorder(cornerRadius: HaloRadius.medium)
        if let message = model.errorMessage {
            ErrorState(layout: .inline, title: String(localized: "Couldn't verify", bundle: .module), message: message)
        }
        if model.isWorking {
            ProgressView().frame(minHeight: 44)
        } else {
            Button { Task { await model.submit() } } label: { Text("Verify with recovery key", bundle: .module).frame(maxWidth: .infinity) }
                .buttonStyle(.haloPrimary)
                .disabled(!canSubmit)
                .accessibilityIdentifier("verify-recovery-key")
            Button(String(localized: "Not now", bundle: .module)) { dismiss() }
                .frame(minHeight: 44)
        }
    }

    @ViewBuilder
    private func incomingRequestContent(_ request: VerificationRequest) -> some View {
        Text("Verification request", bundle: .module).font(HaloTypography.title3)
        Text("\(request.deviceDisplayName ?? request.deviceID) wants to verify with this device.", bundle: .module)
            .font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
        HStack(spacing: HaloSpacing.m) {
            Button(role: .cancel) {
                Task { await model.cancelVerification() }
            } label: {
                Text("Decline", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloSecondary)

            Button {
                Task { await model.acceptVerificationRequest() }
            } label: {
                Text("Compare emojis", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary)
            .accessibilityIdentifier("accept-verification")
        }
    }

    @ViewBuilder
    private func waitingContent(title: String, subtitle: String) -> some View {
        Text(title).font(HaloTypography.title3)
        Text(subtitle)
            .font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
        ProgressView().padding(.vertical, HaloSpacing.s)
        Button(String(localized: "Cancel", bundle: .module)) {
            Task { await model.cancelVerification() }
        }
        .buttonStyle(.haloSecondary)
        .accessibilityIdentifier("cancel-verification")
    }

    @ViewBuilder
    private func comparingEmojisContent(_ emojis: [VerificationEmoji]) -> some View {
        Text("Do these emojis match?", bundle: .module).font(HaloTypography.title3)
        Text("Check that the same 7 emojis appear in the same order on your other device.", bundle: .module)
            .font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)

        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: HaloSpacing.m)], spacing: HaloSpacing.m) {
            ForEach(Array(emojis.enumerated()), id: \.offset) { _, emoji in
                VStack(spacing: HaloSpacing.xs) {
                    Text(emoji.symbol).font(HaloTypography.largeTitle)
                    Text(emoji.description).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).lineLimit(1)
                }
                .padding(.vertical, HaloSpacing.s)
                .frame(maxWidth: .infinity)
                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(emoji.description)
            }
        }
        .accessibilityIdentifier("sas-emojis")

        HStack(spacing: HaloSpacing.m) {
            Button(role: .destructive) {
                Task { await model.declineVerification() }
            } label: {
                Text("They don't match", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloDestructive(.regular))
            .accessibilityIdentifier("decline-sas")

            Button {
                Task { await model.approveVerification() }
            } label: {
                Text("They match", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary)
            .accessibilityIdentifier("approve-sas")
        }
    }

    @ViewBuilder
    private func comparingDecimalsContent(_ decimals: [UInt16]) -> some View {
        Text("Do these numbers match?", bundle: .module).font(HaloTypography.title3)
        Text("Check that the same numbers appear on your other device.", bundle: .module)
            .font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
        Text(decimals.map(String.init).joined(separator: "  "))
            .font(HaloTypography.title.monospacedDigit())
            .padding(HaloSpacing.l)
            .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous))
            .accessibilityIdentifier("sas-decimals")
        HStack(spacing: HaloSpacing.m) {
            Button(role: .destructive) {
                Task { await model.declineVerification() }
            } label: {
                Text("They don't match", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloDestructive(.regular))

            Button {
                Task { await model.approveVerification() }
            } label: {
                Text("They match", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary)
        }
    }

    @ViewBuilder
    private var verifiedContent: some View {
        Text("Device verified", bundle: .module).font(HaloTypography.title3)
        Text("Your encrypted message history is now unlocked.", bundle: .module)
            .font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
        Button {
            dismiss()
        } label: {
            Text("Done", bundle: .module).frame(maxWidth: .infinity)
        }
        .buttonStyle(.haloPrimary)
    }

    @ViewBuilder
    private func statusNoticeContent(title: String, detail: String, buttonTitle: String) -> some View {
        ErrorState(
            title: title,
            message: detail,
            retryTitle: buttonTitle
        ) {
            Task { await model.cancelVerification() }
        }
    }
}
#endif
