#if canImport(SwiftUI)
import HaloBadgeRendering
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Award a badge: pick members (those who can't get it now say why), add an optional message, review, then award. Each
/// recipient accepts or declines it themselves.
struct HaloBadgeAwardView: View {
    let model: HaloBadgeRoomViewModel
    let badgeID: String
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<UserID> = []
    @State private var message = ""
    @State private var search = ""
    @State private var reviewing = false

    var body: some View {
        HaloGroupedList {
            Section {
                TextField(text: $message, axis: .vertical) { Text("Say why (optional)", bundle: .module) }
                    .lineLimit(2...6)
                    .accessibilityIdentifier("badge-award-message")
            } header: {
                Text("Message", bundle: .module)
            } footer: {
                HStack(alignment: .top) {
                    Text("Only the people you award and room admins see the message.", bundle: .module)
                    Spacer()
                    HaloBadgeCounter(text: message, limit: HaloBadgeLimits.message)
                }
            }
            Section {
                ForEach(candidates) { candidate in
                    Button { toggle(candidate) } label: { row(candidate) }
                        .buttonStyle(.haloPressRow)
                        .disabled(candidate.eligibility != .eligible)
                        .accessibilityAddTraits(selected.contains(candidate.id) ? .isSelected : [])
                        .accessibilityIdentifier("badge-candidate-\(candidate.name)")
                }
            } header: {
                Text("Members", bundle: .module)
            } footer: {
                if selected.count >= HaloBadgeLimits.recipients {
                    Text("You can award up to \(HaloBadgeLimits.recipients) people at once.", bundle: .module)
                }
            }
        }
        .searchable(text: $search, prompt: Text("Search members", bundle: .module))
        .navigationTitle(model.badge(badgeID).map { Text("Award \($0.name)", bundle: .module) } ?? Text("Award Badge", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Text("Cancel", bundle: .module) } }
            ToolbarItem(placement: .confirmationAction) {
                Button { reviewing = true } label: { Text("Review", bundle: .module) }
                    .disabled(selected.isEmpty || message.count > HaloBadgeLimits.message)
                    .accessibilityIdentifier("badge-award-review")
            }
        }
        .navigationDestination(isPresented: $reviewing) {
            HaloBadgeAwardReview(model: model, badgeID: badgeID, recipients: candidates(selected), message: message) { dismiss() }
        }
        .onAppear { model.actionError = nil }
    }

    private var candidates: [HaloBadgeCandidate] {
        let all = model.candidates(for: badgeID)
        let query = search.trimmed
        return query.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(query) || $0.id.rawValue.localizedCaseInsensitiveContains(query) }
    }

    private func candidates(_ ids: Set<UserID>) -> [HaloBadgeCandidate] {
        model.candidates(for: badgeID).filter { ids.contains($0.id) }
    }

    private func toggle(_ candidate: HaloBadgeCandidate) {
        if selected.contains(candidate.id) {
            selected.remove(candidate.id)
        } else if selected.count < HaloBadgeLimits.recipients {
            selected.insert(candidate.id)
        }
    }

    private func row(_ candidate: HaloBadgeCandidate) -> some View {
        HStack(spacing: HaloSpacing.m) {
            AvatarCircle(name: candidate.name, imageData: nil, size: 36)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(candidate.name).font(HaloTypography.body).foregroundStyle(HaloColor.textPrimary)
                if let reason = reason(candidate.eligibility) {
                    Text(reason).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                }
            }
            Spacer()
            Image(systemName: selected.contains(candidate.id) ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selected.contains(candidate.id) ? HaloColor.accent : HaloColor.textSecondary)
                .accessibilityHidden(true)
        }
        .opacity(candidate.eligibility == .eligible ? 1 : 0.5)
        .contentShape(Rectangle())
    }

    private func reason(_ eligibility: HaloBadgeEligibility) -> String? {
        switch eligibility {
        case .eligible: nil
        case .alreadyHolds: String(localized: "Already has it or hasn't answered yet", bundle: .module)
        case .notMember: String(localized: "Not in the room", bundle: .module)
        case .issuer: String(localized: "You", bundle: .module)
        case .badgeArchived: String(localized: "Badge archived", bundle: .module)
        }
    }
}

/// The last step before awarding: the badge, who gets it, and the message, as recipients will see them.
struct HaloBadgeAwardReview: View {
    let model: HaloBadgeRoomViewModel
    let badgeID: String
    let recipients: [HaloBadgeCandidate]
    let message: String
    let done: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: HaloSpacing.l) {
                if let record = model.badge(badgeID) {
                    HaloBadgeArt(definition: record.current.definition, size: 160).padding(.top, HaloSpacing.l)
                    Text(record.name).font(HaloTypography.title)
                }
                VStack(alignment: .leading, spacing: HaloSpacing.s) {
                    Text("To", bundle: .module).font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.textSecondary)
                    Text(recipients.map(\.name).formatted(.list(type: .and))).font(HaloTypography.body)
                    if !message.trimmed.isEmpty {
                        Text("Message", bundle: .module).font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.textSecondary)
                            .padding(.top, HaloSpacing.s)
                        Text(message.trimmed).font(HaloTypography.body)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(HaloSpacing.l)
                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium))
                Text("Each person gets a notification and chooses whether to accept it. You can revoke it later.", bundle: .module)
                    .font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                HaloBadgeErrorLine(message: model.actionError)
                Button {
                    Task { if await model.award(badgeID, to: recipients.map(\.id), message: message) { done() } }
                } label: {
                    if model.isWorking { ProgressView() } else { Text("Award Badge", bundle: .module).frame(maxWidth: .infinity) }
                }
                .buttonStyle(.haloPrimary)
                .disabled(model.isWorking || recipients.isEmpty)
                .accessibilityIdentifier("badge-award-confirm")
            }
            .padding(HaloSpacing.l)
        }
        .navigationTitle(Text("Review", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
