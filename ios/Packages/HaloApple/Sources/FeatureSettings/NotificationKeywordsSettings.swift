import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation
import SwiftUI

/// Settings → Notifications → Keywords: words that make a message notify and highlight, kept on the account as push rules
/// Matching is the server's: not case sensitive, whole words.
@MainActor @Observable
public final class NotificationKeywordsViewModel {
    public enum Phase: Equatable { case loading, loaded, failed(String) }

    public private(set) var keywords: [String] = []
    public private(set) var phase: Phase = .loading
    public var draft = ""
    /// Why the last change didn't happen, in words a person reads; `nil` when it did.
    public private(set) var error: String?
    public private(set) var isWorking = false
    private let port: any NotificationKeywordsPort

    public init(port: any NotificationKeywordsPort) { self.port = port }

    public var canAdd: Bool { !isWorking && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public func load() async {
        do {
            keywords = try await port.keywords()
            phase = .loaded
        } catch {
            // A refresh that fails keeps the list that was shown.
            if phase != .loaded { phase = .failed(HaloErrorCopy.message(for: error)) }
        }
    }

    /// Adds the typed keyword. The field is cleared only when the server took it, so a failure leaves the text to retry.
    public func add() async {
        guard !isWorking else { return }
        error = nil
        switch NotificationKeywordPolicy.check(draft, existing: keywords) {
        case .failure(let problem):
            error = Self.message(for: problem)
        case .success(let keyword):
            isWorking = true
            defer { isWorking = false }
            do {
                try await port.add(keyword)
                draft = ""
                keywords = try await port.keywords()
            } catch {
                self.error = HaloErrorCopy.message(for: error)
            }
        }
    }

    public func remove(_ keyword: String) async {
        guard !isWorking else { return }
        error = nil
        isWorking = true
        defer { isWorking = false }
        do {
            try await port.remove(keyword)
            keywords = try await port.keywords()
        } catch {
            self.error = HaloErrorCopy.message(for: error)
        }
    }

    static func message(for problem: NotificationKeywordPolicy.Problem) -> String {
        switch problem {
        case .empty: String(localized: "Type a word first.", bundle: .module)
        case .tooLong: String(localized: "Keep a keyword to \(NotificationKeywordPolicy.maximumLength) characters or fewer.", bundle: .module)
        case .wildcard: String(localized: "A keyword can't contain * or ?.", bundle: .module)
        case .duplicate: String(localized: "That keyword is already in the list.", bundle: .module)
        case .tooMany: String(localized: "You can have up to \(NotificationKeywordPolicy.maximumCount) keywords. Remove one to add another.", bundle: .module)
        }
    }
}

struct NotificationKeywordsView: View {
    @State private var model: NotificationKeywordsViewModel

    init(port: any NotificationKeywordsPort) { _model = State(initialValue: NotificationKeywordsViewModel(port: port)) }

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                LoadingState(.rows(count: 3)).padding(.horizontal, HaloSpacing.l)
            case .failed(let message):
                ErrorState(title: String(localized: "Couldn't load keywords", bundle: .module), message: message) { Task { await model.load() } }
            case .loaded:
                list
            }
        }
        .haloLoadingFade(model.phase == .loading)
        .settingsSubpageChrome(title: String(localized: "Keywords", bundle: .module))
        .task { await model.load() }
    }

    private var list: some View {
        HaloGroupedList {
            Section {
                HStack {
                    TextField(String(localized: "New keyword", bundle: .module), text: $model.draft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit { Task { await model.add() } }
                        .accessibilityIdentifier("keyword-field")
                    Button(String(localized: "Add", bundle: .module)) { Task { await model.add() } }
                        .disabled(!model.canAdd)
                        .accessibilityIdentifier("keyword-add")
                }
                if let message = model.error {
                    Text(message).font(HaloTypography.meta).foregroundStyle(HaloColor.danger)
                        .accessibilityIdentifier("keyword-error")
                }
            } footer: {
                Text("A message that contains the whole word, in any capitals, notifies you and is highlighted. This applies to rooms set to All messages or Mentions and keywords, not to muted rooms. The server can't read encrypted rooms, so keywords may not notify there.", bundle: .module)
            }
            Section {
                if model.keywords.isEmpty {
                    Text("No keywords yet.", bundle: .module).foregroundStyle(.secondary)
                }
                ForEach(model.keywords, id: \.self) { keyword in
                    Text(keyword)
                        .swipeActions {
                            Button(String(localized: "Remove", bundle: .module), role: .destructive) { Task { await model.remove(keyword) } }
                        }
                        .accessibilityAction(named: String(localized: "Remove", bundle: .module)) { Task { await model.remove(keyword) } }
                        .accessibilityIdentifier("keyword-row")
                }
            } header: {
                Text("Your keywords", bundle: .module)
            }
        }
        .refreshable { await model.load() }
    }
}
