import SwiftUI

/// The reasons the report sheet offers. The feature maps them to its own model; the English text sent to the admin lives there.
public enum HaloReportReason: CaseIterable, Sendable, Identifiable {
    case spam, harassment, inappropriate, other
    public var id: Self { self }

    var title: String {
        switch self {
        case .spam: String(localized: "Spam", bundle: .module)
        case .harassment: String(localized: "Harassment or hate", bundle: .module)
        case .inappropriate: String(localized: "Inappropriate content", bundle: .module)
        case .other: String(localized: "Other", bundle: .module)
        }
    }
}

/// The sheet for reporting a message or a room to the homeserver's admin. Holds no logic: the feature supplies the
/// state and the submit action. The wording says plainly who receives the report and that Halo doesn't see it.
public struct HaloReportForm: View {
    public enum Kind: Sendable, Equatable {
        /// A message; `senderName` labels the optional "Also block" switch (`nil`: no switch).
        case message(senderName: String?)
        /// A room; `offersLeave` shows the "Also leave the room" switch.
        case room(offersLeave: Bool)
        /// A room report initiated from a user's profile; `name` labels the optional "Also block" switch.
        case roomUser(name: String)
    }

    public enum Phase: Sendable, Equatable {
        case editing, sending
        case sent(followUpError: String?)
    }

    private let kind: Kind
    private let homeserverHost: String
    private let supportAddress: String?
    private let phase: Phase
    private let canSubmit: Bool
    private let errorMessage: String?
    @Binding private var reason: HaloReportReason?
    @Binding private var otherText: String
    @Binding private var alsoFollowUp: Bool
    private let onSubmit: () -> Void
    private let onClose: () -> Void

    public init(
        kind: Kind, homeserverHost: String, supportAddress: String?, phase: Phase, canSubmit: Bool, errorMessage: String?,
        reason: Binding<HaloReportReason?>, otherText: Binding<String>, alsoFollowUp: Binding<Bool>,
        onSubmit: @escaping () -> Void, onClose: @escaping () -> Void
    ) {
        self.kind = kind
        self.homeserverHost = homeserverHost
        self.supportAddress = supportAddress
        self.phase = phase
        self.canSubmit = canSubmit
        self.errorMessage = errorMessage
        _reason = reason
        _otherText = otherText
        _alsoFollowUp = alsoFollowUp
        self.onSubmit = onSubmit
        self.onClose = onClose
    }

    private var isRoom: Bool {
        switch kind {
        case .room, .roomUser: true
        case .message: false
        }
    }

    private var title: String {
        isRoom ? String(localized: "Report chat", bundle: .module) : String(localized: "Report message", bundle: .module)
    }

    /// Who receives the report, and where to turn when they do nothing.
    private var disclosure: String {
        let first = String(localized: "Your report goes to the admin of \(homeserverHost). Halo doesn't see reports.", bundle: .module)
        guard let supportAddress, !supportAddress.isEmpty else { return first }
        return first + " " + String(localized: "If the admin doesn't act, write to \(supportAddress).", bundle: .module)
    }

    public var body: some View {
        NavigationStack {
            Group {
                if case .sent(let followUpError) = phase {
                    sentView(followUpError: followUpError)
                } else {
                    form
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if case .sent = phase {} else {
                        Button(String(localized: "Cancel", bundle: .module), action: onClose)
                            .disabled(phase == .sending)
                    }
                }
            }
        }
        .interactiveDismissDisabled(phase == .sending)
    }

    private var form: some View {
        Form {
            Section {
                ForEach(HaloReportReason.allCases) { option in
                    Button {
                        reason = option
                    } label: {
                        HStack {
                            Text(option.title).foregroundStyle(HaloColor.textPrimary)
                            Spacer()
                            if reason == option { Image(systemName: "checkmark").foregroundStyle(HaloColor.accent) }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.haloPressRow)
                    .accessibilityAddTraits(reason == option ? .isSelected : [])
                }
                if reason == .other {
                    TextField(String(localized: "Details (optional)", bundle: .module), text: $otherText, axis: .vertical)
                        .lineLimit(1...4)
                        .accessibilityIdentifier("reportDetails")
                }
            } header: {
                Text(isRoom ? String(localized: "Why are you reporting this chat?", bundle: .module) : String(localized: "Why are you reporting this message?", bundle: .module))
            }
            if let toggleTitle {
                Section {
                    Toggle(toggleTitle, isOn: $alsoFollowUp)
                        .accessibilityIdentifier("reportAlsoToggle")
                }
            }
            if let errorMessage {
                Section {
                    Text(errorMessage).foregroundStyle(HaloColor.danger)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("reportError")
                }
            }
            Section {
                Button(action: onSubmit) {
                    HStack {
                        Spacer()
                        if phase == .sending {
                            ProgressView()
                                .accessibilityLabel(String(localized: "Sending report", bundle: .module))
                        } else {
                            Text("Send report", bundle: .module)
                        }
                        Spacer()
                    }
                }
                .disabled(!canSubmit)
                .accessibilityIdentifier("reportSubmit")
            } footer: {
                Text(disclosure)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("reportDisclosure")
            }
        }
    }

    private var toggleTitle: String? {
        switch kind {
        case .message(let name?): String(localized: "Also block \(name)", bundle: .module)
        case .message(nil): nil
        case .room(let offersLeave): offersLeave ? String(localized: "Also leave the chat", bundle: .module) : nil
        case .roomUser(let name): String(localized: "Also block \(name)", bundle: .module)
        }
    }

    private func sentView(followUpError: String?) -> some View {
        VStack(spacing: HaloSpacing.m) {
            Image(systemName: "checkmark.circle.fill")
                .font(HaloTypography.largeTitle)
                .foregroundStyle(HaloColor.accent)
                .accessibilityHidden(true)
            Text("Report sent", bundle: .module)
                .font(HaloTypography.headline)
            Text(disclosure)
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("reportSentDisclosure")
            if let followUpError {
                Text(followUpError)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.danger)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(String(localized: "Done", bundle: .module), action: onClose)
                .buttonStyle(.haloPrimary(.compact))
                .accessibilityIdentifier("reportDone")
        }
        .padding(HaloSpacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}
