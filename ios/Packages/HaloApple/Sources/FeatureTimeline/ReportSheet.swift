#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import SwiftUI

/// Reports another person's message (M20-7, D141): the design system's form over `ReportModel`.
struct ReportSheet: View {
    @Bindable var model: ReportModel
    @Environment(\.dismiss) private var dismiss

    private var reason: Binding<HaloReportReason?> {
        Binding(
            get: { model.reason.map(Self.shown) },
            set: { model.reason = $0.map(Self.stored) }
        )
    }

    private var phase: HaloReportForm.Phase {
        switch model.phase {
        case .editing: .editing
        case .sending: .sending
        case .sent(let error): .sent(followUpError: error)
        }
    }

    var body: some View {
        HaloReportForm(
            kind: .message(senderName: model.followUp.map { $0.name ?? String(localized: "this person", bundle: .module) }),
            homeserverHost: model.context.homeserverHost, supportAddress: model.context.supportAddress,
            phase: phase, canSubmit: model.canSubmit, errorMessage: model.error,
            reason: reason, otherText: $model.otherText, alsoFollowUp: $model.alsoFollowUp,
            onSubmit: { Task { await model.submit() } }, onClose: { dismiss() }
        )
        .presentationDetents([.medium, .large])
    }

    private static func shown(_ reason: ReportModel.Reason) -> HaloReportReason {
        switch reason {
        case .spam: .spam
        case .harassment: .harassment
        case .inappropriate: .inappropriate
        case .other: .other
        }
    }

    private static func stored(_ reason: HaloReportReason) -> ReportModel.Reason {
        switch reason {
        case .spam: .spam
        case .harassment: .harassment
        case .inappropriate: .inappropriate
        case .other: .other
        }
    }
}
#endif
