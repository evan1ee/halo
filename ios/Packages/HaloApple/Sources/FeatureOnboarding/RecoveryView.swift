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

    public init(model: RecoveryViewModel) { self.model = model }

    private var canSubmit: Bool { !model.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "lock.shield").font(.largeTitle).imageScale(.large).foregroundStyle(HaloColor.accent)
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
                case .failed(let code):
                    statusNoticeContent(
                        title: String(localized: "Verification couldn't complete", bundle: .module),
                        detail: String(localized: "Try again with your other device or use your recovery key (\(code)).", bundle: .module),
                        buttonTitle: String(localized: "Try again", bundle: .module))
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .haloFeedback(.success, trigger: model.isVerified)
    }

    @ViewBuilder
    private var idleContent: some View {
        Text("Verify this device", bundle: .module).font(.title3.bold())
        Text("Compare emojis with another signed-in device or enter your recovery key to unlock encrypted history.", bundle: .module)
            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)

        Button {
            Task { await model.requestDeviceVerification() }
        } label: {
            Label(String(localized: "Verify with another device", bundle: .module), systemImage: "iphone.gen3.radiowaves.left.and.right")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .accessibilityIdentifier("verify-other-device")

        Divider().padding(.vertical, 4)

        SecureField(String(localized: "Recovery key", bundle: .module), text: $model.key).textFieldStyle(.roundedBorder)
            .focused($keyFocused)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .submitLabel(.go).onSubmit { if canSubmit { Task { await model.submit() } } }
        if let message = model.errorMessage {
            ErrorState(layout: .inline, title: String(localized: "Couldn't verify", bundle: .module), message: message)
        }
        if model.isWorking {
            ProgressView().frame(minHeight: 44)
        } else {
            Button { Task { await model.submit() } } label: { Text("Verify with recovery key", bundle: .module).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .disabled(!canSubmit)
                .accessibilityIdentifier("verify-recovery-key")
            Button(String(localized: "Not now", bundle: .module)) { dismiss() }
        }
    }

    @ViewBuilder
    private func incomingRequestContent(_ request: VerificationRequest) -> some View {
        Text("Verification request", bundle: .module).font(.title3.bold())
        Text("\(request.deviceDisplayName ?? request.deviceID) wants to verify with this device.", bundle: .module)
            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        HStack(spacing: 12) {
            Button(role: .cancel) {
                Task { await model.cancelVerification() }
            } label: {
                Text("Decline", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)

            Button {
                Task { await model.acceptVerificationRequest() }
            } label: {
                Text("Compare emojis", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("accept-verification")
        }
    }

    @ViewBuilder
    private func waitingContent(title: String, subtitle: String) -> some View {
        Text(title).font(.title3.bold())
        Text(subtitle)
            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        ProgressView().padding(.vertical, 8)
        Button(String(localized: "Cancel", bundle: .module)) {
            Task { await model.cancelVerification() }
        }
        .accessibilityIdentifier("cancel-verification")
    }

    @ViewBuilder
    private func comparingEmojisContent(_ emojis: [VerificationEmoji]) -> some View {
        Text("Do these emojis match?", bundle: .module).font(.title3.bold())
        Text("Check that the same 7 emojis appear in the same order on your other device.", bundle: .module)
            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)

        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 12)], spacing: 12) {
            ForEach(Array(emojis.enumerated()), id: \.offset) { _, emoji in
                VStack(spacing: 4) {
                    Text(emoji.symbol).font(.largeTitle)
                    Text(emoji.description).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .accessibilityIdentifier("sas-emojis")

        HStack(spacing: 12) {
            Button(role: .destructive) {
                Task { await model.declineVerification() }
            } label: {
                Text("They don't match", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier("decline-sas")

            Button {
                Task { await model.approveVerification() }
            } label: {
                Text("They match", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("approve-sas")
        }
    }

    @ViewBuilder
    private func comparingDecimalsContent(_ decimals: [UInt16]) -> some View {
        Text("Do these numbers match?", bundle: .module).font(.title3.bold())
        Text("Check that the same numbers appear on your other device.", bundle: .module)
            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        Text(decimals.map(String.init).joined(separator: "  "))
            .font(.title2.monospacedDigit().bold())
            .padding()
            .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityIdentifier("sas-decimals")
        HStack(spacing: 12) {
            Button(role: .destructive) {
                Task { await model.declineVerification() }
            } label: {
                Text("They don't match", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)

            Button {
                Task { await model.approveVerification() }
            } label: {
                Text("They match", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    @ViewBuilder
    private var verifiedContent: some View {
        Text("Device verified", bundle: .module).font(.title3.bold())
        Text("Your encrypted message history is now unlocked.", bundle: .module)
            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        Button {
            dismiss()
        } label: {
            Text("Done", bundle: .module).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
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
