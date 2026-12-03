#if canImport(SwiftUI)
import HaloDesignSystem
import SwiftUI

/// Settings → Message search (MESSAGE_SEARCH FR-14): how far reading has come, how much room it takes, pausing and starting over.
@MainActor
public struct SearchIndexSettingsActions {
    public struct Status: Sendable, Equatable {
        public let progress: String
        public let size: StorageSize
        public init(progress: String, size: StorageSize) {
            self.progress = progress
            self.size = size
        }
    }

    public let status: @Sendable () async -> Status?
    public let isPaused: () -> Bool
    public let setPaused: (Bool) -> Void
    public let usesMobileData: () -> Bool
    public let setUsesMobileData: (Bool) -> Void
    public let rebuild: () async -> Bool

    public init(
        status: @escaping @Sendable () async -> Status?, isPaused: @escaping () -> Bool, setPaused: @escaping (Bool) -> Void,
        usesMobileData: @escaping () -> Bool, setUsesMobileData: @escaping (Bool) -> Void, rebuild: @escaping () async -> Bool
    ) {
        self.status = status
        self.isPaused = isPaused
        self.setPaused = setPaused
        self.usesMobileData = usesMobileData
        self.setUsesMobileData = setUsesMobileData
        self.rebuild = rebuild
    }
}

struct SearchIndexSettingsSection: View {
    let actions: SearchIndexSettingsActions
    @State private var status: SearchIndexSettingsActions.Status?
    @State private var paused = false
    @State private var mobileData = false
    @State private var confirming = false
    @State private var rebuilding = false

    var body: some View {
        Section {
            if let status {
                LabeledContent(String(localized: "Progress", bundle: .module), value: status.progress).accessibilityIdentifier("search-progress")
                LabeledContent(status.size.name, value: status.size.formatted)
            }
            Toggle(String(localized: "Pause reading older messages", bundle: .module), isOn: $paused)
                .accessibilityIdentifier("search-pause")
                .onChange(of: paused) { _, value in actions.setPaused(value) }
            Toggle(String(localized: "Use mobile data", bundle: .module), isOn: $mobileData)
                .accessibilityIdentifier("search-mobile-data")
                .onChange(of: mobileData) { _, value in actions.setUsesMobileData(value) }
            Button(rebuilding ? String(localized: "Deleting…", bundle: .module) : String(localized: "Delete and rebuild search index", bundle: .module), role: .destructive) { confirming = true }
                .disabled(rebuilding)
                .accessibilityIdentifier("search-rebuild")
        } header: {
            Text("Message search", bundle: .module)
        } footer: {
            Text("Halo reads your chats back to their start so you can search them, encrypted ones included. The index stays on this device and is unreadable while it is locked.", bundle: .module)
        }
        .task {
            paused = actions.isPaused()
            mobileData = actions.usesMobileData()
            while !Task.isCancelled {
                status = await actions.status()
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
        .alert(String(localized: "Delete the search index?", bundle: .module), isPresented: $confirming) {
            Button(String(localized: "Delete and rebuild", bundle: .module), role: .destructive) {
                rebuilding = true
                Task {
                    _ = await actions.rebuild()
                    status = await actions.status()
                    rebuilding = false
                }
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("Your messages stay. Halo reads them again, which can take a while.", bundle: .module)
        }
    }
}
#endif
