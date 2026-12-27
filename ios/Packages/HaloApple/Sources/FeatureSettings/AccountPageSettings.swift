import Foundation
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation
import SwiftUI

/// The account's website, for accounts that sign in through the browser: where it is, and how the app shows it.
public struct AccountPageActions: Sendable {
    public let port: any AccountPagePort
    /// Shows the page in the system's browser sheet; returns when the person closed it.
    public let show: @MainActor @Sendable (URL) async -> Void

    public init(port: any AccountPagePort, show: @escaping @MainActor @Sendable (URL) async -> Void) {
        self.port = port
        self.show = show
    }
}

@MainActor @Observable
public final class AccountPageModel {
    /// Whether the server names this page; the button is offered only then.
    public private(set) var isAvailable = false
    public private(set) var isOpen = false
    public private(set) var failed = false
    private let page: AccountPage
    private let actions: AccountPageActions

    public init(page: AccountPage, actions: AccountPageActions) {
        self.page = page
        self.actions = actions
    }

    public func load() async {
        let address = try? await actions.port.address(of: page)  // best-effort: without an address the screen keeps its text about the provider's website
        isAvailable = address != nil
    }

    /// Shows `page` (this model's own when `nil`), falling back to `fallback` when the server returns no address for the
    /// primary page, and returns once it is closed; `false` when it couldn't be shown.
    @discardableResult
    public func open(_ other: AccountPage? = nil, fallback: AccountPage? = nil) async -> Bool {
        guard !isOpen else { return false }
        isOpen = true
        failed = false
        defer { isOpen = false }
        var resolved = try? await actions.port.address(of: other ?? page)  // best-effort: `failed` tells the person
        if resolved == nil, let fallback {
            resolved = try? await actions.port.address(of: fallback)  // best-effort: `failed` tells the person
        }
        guard let address = resolved else {
            failed = true
            return false
        }
        await actions.show(address)
        return true
    }
}

/// A row that leads to the account's website.
struct AccountPageButton: View {
    let title: String
    let model: AccountPageModel
    let action: () async -> Void

    var body: some View {
        Button { Task { await action() } } label: {
            HStack {
                Text(title)
                Spacer(minLength: HaloSpacing.s)
                Image(systemName: "arrow.up.right")
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .disabled(model.isOpen)
        .accessibilityHint(Text("Opens your account page in a browser", bundle: .module))
        if model.failed {
            Text("Your account page couldn't be opened. Check your connection and try again.", bundle: .module)
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.danger)
        }
    }
}
