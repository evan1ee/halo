import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation
import SwiftUI

/// Settings → Privacy → Invitations. The homeserver does the blocking, so the switch shows only what the server confirmed.
@MainActor @Observable
public final class InviteBlockingModel {
    public enum Status: Sendable, Equatable {
        case checking
        /// The server couldn't be asked: neither on nor off is known.
        case unknown
        case known(InviteBlocking)
    }

    public private(set) var status: Status = .checking
    /// The value being saved; the switch keeps showing the confirmed one meanwhile.
    public private(set) var isSaving = false
    public private(set) var saveFailed = false
    private var changedWhileSaving = false
    private let port: any InviteBlockingPort

    public init(port: any InviteBlockingPort) { self.port = port }

    /// Reads the setting now and again whenever it changes, on any device, until the task ends.
    public func follow() async {
        for await _ in port.changes() { await load() }
    }

    public func load() async {
        // An answer from before the save would undo what the save confirmed.
        guard !isSaving else { changedWhileSaving = true; return }
        do throws(HaloError) {
            let answer = try await port.state()
            guard !isSaving else { changedWhileSaving = true; return }
            status = .known(answer)
        } catch {
            guard !isSaving, error != .cancelled else { return }
            status = .unknown
        }
    }

    public func set(_ blocked: Bool) async {
        guard !isSaving, case .known(let current) = status, current != .unsupported, current != (blocked ? .on : .off) else { return }
        isSaving = true
        saveFailed = false
        var confirmed = false
        do throws(HaloError) {
            let answer = try await port.setBlocked(blocked)
            status = .known(answer)
            confirmed = answer == (blocked ? .on : .off)
        } catch {
            confirmed = false
        }
        isSaving = false
        saveFailed = !confirmed
        // A failed save may still have reached the server.
        if !confirmed || changedWhileSaving {
            changedWhileSaving = false
            await load()
        }
    }
}

struct InviteBlockingSection: View {
    let model: InviteBlockingModel

    var body: some View {
        Section {
            switch model.status {
            case .checking:
                row { ProgressView().controlSize(.small) }
            case .unknown:
                row { Text("Unknown", bundle: .module).foregroundStyle(HaloColor.textSecondary) }
                Button(String(localized: "Try again", bundle: .module)) { Task { await model.load() } }
                    .accessibilityIdentifier("block-invitations-retry")
            case .known(.unsupported):
                row { Text("Not available", bundle: .module).foregroundStyle(HaloColor.textSecondary) }
            case .known(let setting):
                Toggle(isOn: Binding(get: { setting == .on }, set: { value in Task { await model.set(value) } })) {
                    HStack(spacing: HaloSpacing.s) {
                        title
                        if model.isSaving { ProgressView().controlSize(.small) }
                    }
                }
                .disabled(model.isSaving)
                .accessibilityIdentifier("block-invitations")
            }
            if model.saveFailed {
                Text("The setting couldn't be saved. Check your connection and try again.", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.danger)
            }
        } header: {
            Text("Invitations", bundle: .module)
        } footer: {
            footer
        }
    }

    private var title: Text { Text("Block new invitations", bundle: .module) }

    private func row(@ViewBuilder _ value: () -> some View) -> some View {
        LabeledContent(content: value) { title }
            .accessibilityIdentifier("block-invitations")
    }

    private var footer: Text {
        switch model.status {
        case .checking: Text("Asking your server…", bundle: .module)
        case .unknown: Text("Your server couldn't be reached, so Halo can't tell whether invitations are blocked.", bundle: .module)
        case .known(.unsupported): Text("Your server doesn't offer this, so anyone can still invite you. You can decline an invitation or block the person who sent it.", bundle: .module)
        case .known(.otherRule): Text("Another app set its own rule for invitations, which Halo can't show. Turning this on replaces it.", bundle: .module)
        case .known: Text("When this is on, your server turns away every new invitation, so nobody can start a chat with you or add you to a room. You can still start chats and join rooms yourself. Applies to all your devices.", bundle: .module)
        }
    }
}
