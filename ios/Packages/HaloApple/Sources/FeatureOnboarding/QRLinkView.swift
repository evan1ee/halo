#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Both screens of a QR sign-in, shown as a sheet: on the new device and on the signed-in one.
public struct QRLinkView: View {
    @State private var model: QRLinkViewModel
    @Environment(\.dismiss) private var dismiss

    public init(model: QRLinkViewModel) { _model = State(initialValue: model) }

    public var body: some View {
        NavigationStack {
            ScrollView { QRLinkContent(model: model, onDone: { dismiss() }) }
                .scrollDismissesKeyboard(.interactively)
                .navigationTitle(model.side == .signedInDevice
                    ? String(localized: "Link a device", bundle: .module)
                    : String(localized: "Sign in with QR code", bundle: .module))
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    if model.phase != .step(.done) {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(String(localized: "Cancel", bundle: .module)) { dismiss() }
                                .accessibilityIdentifier("qr-cancel")
                        }
                    }
                }
        }
        // A swipe by accident would end an attempt that two devices are in the middle of.
        .interactiveDismissDisabled(model.isRunning)
        .task { await model.observe() }
        .onDisappear { Task { await model.close() } }
        #if canImport(UIKit)
        // Most steps wait for the other device without a touch; a phone that locks itself is suspended and loses the attempt.
        .onChange(of: model.needsScreenOn, initial: true) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #endif
    }
}

/// The scrolled column of `QRLinkView`, also rendered by the visual regression suite (`ImageRenderer` skips `ScrollView`).
struct QRLinkContent: View {
    @Bindable var model: QRLinkViewModel
    var onDone: () -> Void = {}
    @FocusState private var digitsFocused: Bool
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: HaloSpacing.l) {
            switch model.phase {
            case .intro: intro
            case .scanning: scanner
            case .step(let step): content(step)
            }
        }
        .padding(.horizontal, HaloSpacing.xl)
        .padding(.vertical, HaloSpacing.l)
        .frame(maxWidth: 520)  // a readable column on iPad
        .frame(maxWidth: .infinity)
        .haloFeedback(.success, trigger: model.phase == .step(.done))
        .haloFeedback(.failure, trigger: model.errorMessage)
    }

    // MARK: Before an attempt

    @ViewBuilder
    private var intro: some View {
        symbol("qrcode")
        if model.side == .signedInDevice {
            heading(
                String(localized: "Add another device", bundle: .module),
                String(localized: "Sign in on a new device without your password or recovery key. On that device, choose Sign in with QR code.", bundle: .module))
            Label(
                String(localized: "Only link a device you have in front of you. It gets full access to your account and your messages.", bundle: .module),
                systemImage: "exclamationmark.shield")
                .font(HaloTypography.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .padding(HaloSpacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                .haloContrastBorder(cornerRadius: HaloRadius.medium)
        } else {
            heading(
                String(localized: "Use a device that's signed in", bundle: .module),
                String(localized: "In Halo on that device, open Settings, then Devices, then Link a device. No password or recovery key needed.", bundle: .module))
        }
        // The server drops the exchange 60 s after the code was made, whatever happens in between (Synapse 1.165.0).
        note(String(localized: "Have both devices ready: from the code to the approval, you have about a minute. If your server's page asks you to sign in, do that and then start again.", bundle: .module))
        if let problem = model.cameraProblem { cameraProblem(problem) }
        VStack(spacing: HaloSpacing.s) {
            // The new device scans by default, so the signed-in one shows.
            if model.side == .signedInDevice {
                showButton.buttonStyle(.haloPrimary)
                scanButton.buttonStyle(.haloSecondary)
            } else {
                scanButton.buttonStyle(.haloPrimary)
                if model.canShowCode { showButton.buttonStyle(.haloSecondary) }
            }
        }
        // Before a server is chosen Halo can't tell whether it supports this.
        if model.side == .newDevice(canShowCode: false) {
            note(String(localized: "QR code sign-in works only on servers that use Matrix Authentication Service (MAS) with QR sign-in turned on.", bundle: .module))
                .accessibilityIdentifier("qr-server-note")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var showButton: some View {
        Button { Task { await model.showCode() } } label: {
            Label(String(localized: "Show a code", bundle: .module), systemImage: "qrcode").frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("qr-show")
    }

    private var scanButton: some View {
        Button { Task { await model.scanCode() } } label: {
            Label(String(localized: "Scan a code", bundle: .module), systemImage: "qrcode.viewfinder").frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("qr-scan")
    }

    @ViewBuilder
    private func cameraProblem(_ problem: QRLinkViewModel.CameraProblem) -> some View {
        let instead = model.canShowCode
            ? String(localized: "You can show a code here and scan it with the other device instead.", bundle: .module)
            : String(localized: "To show a code here instead, go back, enter your server and choose Sign in with QR code there.", bundle: .module)
        switch problem {
        case .denied(canOpenSettings: true):
            ErrorState(
                layout: .inline, icon: "camera", title: String(localized: "Halo can't use the camera", bundle: .module),
                message: String(localized: "Allow it in Settings to scan.", bundle: .module) + " " + instead,
                retryTitle: String(localized: "Open Settings", bundle: .module), onRetry: openSettings)
        case .denied, .unavailable:
            ErrorState(layout: .inline, icon: "camera", title: String(localized: "The camera isn't available", bundle: .module), message: instead)
        }
    }

    private func openSettings() {
        #if canImport(UIKit)
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        #endif
    }

    @ViewBuilder
    private var scanner: some View {
        heading(
            String(localized: "Scan the other device's code", bundle: .module),
            model.side == .signedInDevice
                ? String(localized: "On the new device, choose Sign in with QR code, then Show a code.", bundle: .module)
                : String(localized: "On the signed-in device, open Settings, Devices, Link a device, then Show a code.", bundle: .module))
        #if canImport(UIKit)
        QRScannerView(onCode: { code in Task { await model.scanned(code) } }, onFailure: { model.scannerFailed() })
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .accessibilityElement()
            .accessibilityLabel(String(localized: "Camera", bundle: .module))
            .accessibilityHint(String(localized: "Point it at the code on your other device.", bundle: .module))
        #endif
        if model.sawOtherCode {
            Text("That isn't a sign-in code. Point the camera at the one on your other device.", bundle: .module)
                .font(HaloTypography.meta).foregroundStyle(HaloColor.danger).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        Button { Task { await model.startOver() } } label: { Text("Back", bundle: .module).frame(maxWidth: .infinity) }
            .buttonStyle(.haloSecondary)
    }

    // MARK: During an attempt

    @ViewBuilder
    private func content(_ step: QRSignInStep) -> some View {
        switch step {
        case .starting: working(String(localized: "Connecting…", bundle: .module))
        case .showingCode(let code):
            heading(
                String(localized: "Scan this code", bundle: .module),
                model.side == .signedInDevice
                    ? String(localized: "On the new device, choose Sign in with QR code, then Scan a code.", bundle: .module)
                    : String(localized: "On the signed-in device, open Settings, Devices, Link a device, then Scan a code.", bundle: .module))
            HaloQRCode(data: code.bytes)
                .frame(maxWidth: 300)
                .accessibilityElement()
                .accessibilityLabel(String(localized: "QR code for your other device", bundle: .module))
                .accessibilityAddTraits(.isImage)
                .accessibilityIdentifier("qr-code")
            Text("The code works for about a minute.", bundle: .module)
                .font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
        case .enteringDigits, .checkingDigits: digitsEntry(isBusy: step == .checkingDigits)
        case .showingDigits(let digits):
            heading(
                String(localized: "Type these digits on the other device", bundle: .module),
                String(localized: "They prove that your two devices are talking to each other.", bundle: .module))
            Text(verbatim: digits)
                .font(HaloTypography.largeTitle.monospacedDigit())
                .padding(HaloSpacing.l)
                .frame(minWidth: 120)
                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                .speechSpellsOutCharacters()
                .accessibilityIdentifier("qr-digits")
            working(String(localized: "Waiting for the other device…", bundle: .module))
        case .approving(_, let opened): approval(opened: opened)
        case .waitingForApproval(let userCode):
            heading(
                String(localized: "Approve on the other device", bundle: .module),
                String(localized: "Enter this code on its approval page. If the page already shows a code, approve only if it's this one.", bundle: .module))
            Text(verbatim: userCode)
                .font(HaloTypography.title.monospaced())
                .padding(HaloSpacing.l)
                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                .speechSpellsOutCharacters()
                .accessibilityIdentifier("qr-user-code")
            working(String(localized: "Waiting for approval…", bundle: .module))
        case .syncingKeys: working(String(localized: "Handing over your encryption keys…", bundle: .module))
        case .done:
            symbol("checkmark.shield.fill", color: HaloColor.success)
            if model.side == .signedInDevice {
                heading(
                    String(localized: "Device linked", bundle: .module),
                    String(localized: "It's signed in and verified, and can read your encrypted messages.", bundle: .module))
                Button(action: onDone) { Text("Done", bundle: .module).frame(maxWidth: .infinity) }
                    .buttonStyle(.haloPrimary)
                    .accessibilityIdentifier("qr-done")
            } else {
                heading(String(localized: "You're signed in", bundle: .module), String(localized: "This device is verified.", bundle: .module))
            }
        case .failed:
            ErrorState(
                title: model.side == .signedInDevice
                    ? String(localized: "The device wasn't linked", bundle: .module)
                    : String(localized: "You're not signed in", bundle: .module),
                message: model.errorMessage ?? "", retryTitle: String(localized: "Start again", bundle: .module)
            ) { Task { await model.startOver() } }
        }
    }

    @ViewBuilder
    private func digitsEntry(isBusy: Bool) -> some View {
        heading(
            String(localized: "Enter the two digits", bundle: .module),
            String(localized: "The other device shows them. If it doesn't, cancel: something else scanned your code.", bundle: .module))
        TextField(text: $model.digits, prompt: Text(verbatim: "00")) { Text("Two digits", bundle: .module) }
            #if os(iOS)
            .keyboardType(.numberPad)
            #endif
            .font(HaloTypography.largeTitle.monospacedDigit())
            .multilineTextAlignment(.center)
            .padding(HaloSpacing.m)
            .frame(maxWidth: 160)
            .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .haloContrastBorder(cornerRadius: HaloRadius.medium)
            .focused($digitsFocused)
            .disabled(isBusy)
            .onAppear { digitsFocused = true }
            .accessibilityIdentifier("qr-digits-field")
        Button { Task { await model.submitDigits() } } label: {
            HStack(spacing: HaloSpacing.s) {
                if isBusy { ProgressView().controlSize(.small) }
                Text("Continue", bundle: .module)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.haloPrimary)
        .disabled(!model.canSubmitDigits || isBusy)
        .accessibilityIdentifier("qr-submit-digits")
    }

    @ViewBuilder
    private func approval(opened: Bool) -> some View {
        symbol("person.badge.shield.checkmark")
        heading(
            String(localized: "Approve the new device", bundle: .module),
            String(localized: "On your server's page, enter the code the new device shows. If the page already shows a code, approve only if it's the same. Then close the page.", bundle: .module))
        if opened {
            working(String(localized: "Waiting for approval…", bundle: .module))
            Button { Task { await model.openApprovalPage() } } label: { Text("Open the page again", bundle: .module).frame(maxWidth: .infinity) }
                .buttonStyle(.haloSecondary)
        } else {
            Button { Task { await model.openApprovalPage() } } label: { Text("Continue", bundle: .module).frame(maxWidth: .infinity) }
                .buttonStyle(.haloPrimary)
                .accessibilityIdentifier("qr-approve")
        }
    }

    // MARK: Pieces

    private func symbol(_ name: String, color: Color = HaloColor.accent) -> some View {
        Image(systemName: name)
            .font(HaloTypography.largeTitle).imageScale(.large)
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(spacing: HaloSpacing.xs) {
            Text(title).font(HaloTypography.title3).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(detail).font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func working(_ text: String) -> some View {
        HStack(spacing: HaloSpacing.s) {
            ProgressView().controlSize(.small)
            Text(text).font(HaloTypography.subheadline).foregroundStyle(HaloColor.textSecondary)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
#endif
