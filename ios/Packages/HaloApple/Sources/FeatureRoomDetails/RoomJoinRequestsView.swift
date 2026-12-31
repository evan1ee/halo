import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Who asks to join the chat, each with Approve and Decline.
struct RoomJoinRequestsView: View {
    let model: RoomJoinRequestsModel
    @State private var declining: RoomJoinRequest?
    @State private var attempt = 0

    var body: some View {
        HaloGroupedList {
            if !model.requests.isEmpty {
                Section {
                    ForEach(model.requests) { request in
                        RoomJoinRequestRow(
                            request: request, answers: model.answers, isAnswering: model.answering == request.id, isDisabled: model.answering != nil,
                            loadAvatar: { await model.avatarData($0) },
                            onApprove: { Task { await model.approve(request) } }, onDecline: { declining = request })
                    }
                } footer: {
                    if model.answers.canApprove {
                        Text("Approving sends an invitation. The person is in the chat once they accept it.", bundle: .module)
                    }
                }
            }
        }
        .overlay {
            if model.requests.isEmpty {
                if let error = model.loadError {
                    ErrorState(title: String(localized: "Couldn't load the requests", bundle: .module), message: error) { attempt += 1 }
                } else if model.hasLoaded {
                    EmptyState(
                        icon: "person.crop.circle.badge.checkmark", title: String(localized: "No open requests", bundle: .module),
                        message: String(localized: "When someone asks to join, you can answer here.", bundle: .module))
                } else {
                    LoadingState(.rows(count: 3)).padding(.horizontal, HaloSpacing.l)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let error = model.answerError {
                HaloBanner(tone: .danger, icon: "exclamationmark.triangle.fill", message: error, onDismiss: { model.dismissAnswerError() })
                    .accessibilityIdentifier("joinRequestError")
            }
        }
        .haloFeedback(.failure, trigger: model.answerError)
        .haloTopFade(model.requests.isEmpty ? .plain : .grouped)  // an empty list draws the plain background
        .navigationTitle(String(localized: "Requests to join", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .task(id: attempt) { await model.follow() }
        .alert(
            String(localized: "Decline \(declining?.title ?? "")?", bundle: .module),
            isPresented: Binding(get: { declining != nil }, set: { if !$0 { declining = nil } }), presenting: declining
        ) { request in
            Button(String(localized: "Decline", bundle: .module), role: .destructive) { Task { await model.decline(request) } }
                .accessibilityIdentifier("confirmDeclineJoinRequest")
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: { _ in
            Text("They aren't told why, and they can ask again.", bundle: .module)
        }
    }
}

struct RoomJoinRequestRow: View {
    let request: RoomJoinRequest
    let answers: RoomJoinRequestAnswers
    let isAnswering: Bool
    let isDisabled: Bool
    let loadAvatar: @MainActor (MediaRef) async -> Data?
    let onApprove: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            HStack(alignment: .top, spacing: HaloSpacing.s) {
                AvatarLoader(name: request.title, ref: request.avatar, size: 40, load: loadAvatar)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(request.title)
                        .font(HaloTypography.bodyEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                    // The name is the person's own choice; the ID is what tells two people apart.
                    if request.title != request.user.rawValue {
                        Text(request.user.rawValue).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                    }
                    if let date = request.date {
                        Text(date, format: .relative(presentation: .named)).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                    }
                    if let reason = request.reason {
                        Text(reason).font(HaloTypography.body).foregroundStyle(HaloColor.textPrimary).padding(.top, HaloSpacing.xxs)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if isAnswering {
                ProgressView().accessibilityLabel(String(localized: "Sending your answer", bundle: .module))
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: HaloSpacing.s) { buttons }
                    VStack(alignment: .leading, spacing: HaloSpacing.s) { buttons }
                }
                .disabled(isDisabled)
            }
        }
        .padding(.vertical, HaloSpacing.xs)
    }

    @ViewBuilder
    private var buttons: some View {
        if answers.canApprove {
            Button(String(localized: "Approve", bundle: .module), action: onApprove)
                .buttonStyle(.haloPrimarySolid(.small))
                .accessibilityLabel(String(localized: "Approve \(request.title)", bundle: .module))
                .accessibilityIdentifier("approve-\(request.user.rawValue)")
        }
        if answers.canDecline {
            Button(String(localized: "Decline", bundle: .module), action: onDecline)
                .buttonStyle(.haloSecondary(.small))
                .accessibilityLabel(String(localized: "Decline \(request.title)", bundle: .module))
                .accessibilityIdentifier("decline-\(request.user.rawValue)")
        }
    }
}
