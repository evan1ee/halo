import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import HaloLifeRendering
import SwiftUI

/// What may be shared, where, and what is shared automatically (LIFESHARE §3.6, §3.7).
struct LifeShareSettingsView: View {
    let model: LifeShareViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var addingRoom = false

    var body: some View {
        Form {
            Section {
                ForEach(LifeSignal.allCases, id: \.self) { signal in
                    Toggle(isOn: Binding(get: { model.policy.sharedSignals.contains(signal) },
                                         set: { on in Task { await model.setShared(signal, on) } })) {
                        Label { Text(LifeSignalStyle(signal).title) } icon: {
                            Image(systemName: LifeSignalStyle(signal).iconName).foregroundStyle(LifeSignalStyle(signal).accent)
                        }
                    }
                    .accessibilityIdentifier("lifeshare-signal-\(signal.rawValue)")
                }
            } header: {
                Text("Share", bundle: .module)
            } footer: {
                Text("Letting Halo read Apple Health doesn't share anything. You choose what to share and with whom.", bundle: .module)
            }

            Section {
                Toggle(String(localized: "Sleep stage timeline", bundle: .module),
                       isOn: Binding(get: { model.policy.includesSleepStages }, set: { on in Task { await model.setIncludesSleepStages(on) } }))
                Toggle(String(localized: "Workout heart rate", bundle: .module),
                       isOn: Binding(get: { model.policy.includesHeartRate }, set: { on in Task { await model.setIncludesHeartRate(on) } }))
            } header: {
                Text("Include", bundle: .module)
            } footer: {
                Text("Totals are always included. You can still change these for one share in its preview.", bundle: .module)
            }

            Section {
                Toggle(String(localized: "Share automatically", bundle: .module),
                       isOn: Binding(get: { model.policy.automaticSharing }, set: { on in Task { await model.setAutomaticSharing(on) } }))
                    .accessibilityIdentifier("lifeshare-automatic")
                if let report = model.lastAutomation { automationStatus(report) }
            } header: {
                Text("Automatic sharing", bundle: .module)
            } footer: {
                Text("""
                    Off by default. When on, Halo shares only the signals you turn on for each chat below: sleep after you wake, \
                    workouts when they end, activity and the recap in the evening. Only what happens after you turn this on is \
                    shared, each once. iOS decides when Halo can run in the background, so shares can arrive late.
                    """, bundle: .module)
            }

            Section {
                ForEach(model.policy.configuredRooms, id: \.self) { room in
                    NavigationLink {
                        RoomRuleView(model: model, room: room)
                    } label: {
                        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                            Text(model.roomName(room))
                            Text(summary(of: model.rule(for: room)))
                                .font(HaloTypography.meta)
                                .foregroundStyle(HaloColor.textSecondary)
                        }
                    }
                }
                Button { addingRoom = true } label: {
                    Label(String(localized: "Set up a chat", bundle: .module), systemImage: "plus")
                }
                .accessibilityIdentifier("lifeshare-add-chat")
            } header: {
                Text("Chats", bundle: .module)
            } footer: {
                Text("Every chat allows sharing by hand. Set up a chat to stop a signal there or share it automatically.", bundle: .module)
            }

            Section {
                Text("To change what Halo may read, open the Health app → your profile → Privacy → Apps → Halo.", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
            } header: {
                Text("Apple Health", bundle: .module)
            }
            if let error = model.settingsError {
                Section { Text(error).foregroundStyle(HaloColor.warning) }
            }
        }
        .navigationTitle(Text("LifeShare Settings", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Done", bundle: .module)) { dismiss() }
            }
        }
        .sheet(isPresented: $addingRoom) {
            NavigationStack {
                List(model.rooms.filter { model.policy.rule(for: $0.id).isDefault }) { room in
                    NavigationLink(room.name) { RoomRuleView(model: model, room: room.id) }
                }
                .navigationTitle(Text("Choose a chat", bundle: .module))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Close", bundle: .module)) { addingRoom = false }
                    }
                }
            }
        }
    }

    private func automationStatus(_ report: LifeAutomationReport) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
            Text("Last run \(report.ranAt.formatted(.relative(presentation: .named))): \(report.queued.count) shared", bundle: .module)
                .font(HaloTypography.meta)
            ForEach(Array(report.failures.enumerated()), id: \.offset) { _, failure in
                Text("Couldn't share \(LifeSignalStyle(failure.signal).title) to \(model.roomName(failure.room)). Halo will try again.", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.warning)
            }
        }
    }

    private func summary(of rule: RoomLifeRule) -> String {
        if rule.blocked == Set(LifeSignal.allCases) { return String(localized: "Sharing stopped", bundle: .module) }
        var parts: [String] = []
        if !rule.automatic.isEmpty {
            parts.append(String(localized: "Automatic: \(rule.automatic.sorted().map { LifeSignalStyle($0).title }.formatted(.list(type: .and)))", bundle: .module))
        }
        if !rule.blocked.isEmpty {
            parts.append(String(localized: "Stopped: \(rule.blocked.sorted().map { LifeSignalStyle($0).title }.formatted(.list(type: .and)))", bundle: .module))
        }
        return parts.joined(separator: " · ")
    }
}

/// One chat's rule: per signal, allowed by hand and shared automatically; "Stop sharing" for all of it.
struct RoomRuleView: View {
    let model: LifeShareViewModel
    let room: RoomID
    @State private var confirmingStop = false

    var body: some View {
        Form {
            ForEach(LifeSignal.allCases, id: \.self) { signal in
                Section {
                    Toggle(String(localized: "Allow sharing", bundle: .module),
                           isOn: Binding(get: { !model.rule(for: room).blocked.contains(signal) },
                                         set: { on in Task { await model.set(signal, in: room, allowed: on) } }))
                    Toggle(String(localized: "Share automatically", bundle: .module),
                           isOn: Binding(get: { model.rule(for: room).automatic.contains(signal) },
                                         set: { on in Task { await model.set(signal, in: room, automatic: on) } }))
                        .disabled(!model.policy.automaticSharing || !model.policy.sharedSignals.contains(signal))
                } header: {
                    Label { Text(LifeSignalStyle(signal).title) } icon: { Image(systemName: LifeSignalStyle(signal).iconName) }
                }
            }
            if !model.policy.automaticSharing {
                Section {
                    Text("Turn on Share automatically in LifeShare settings first.", bundle: .module)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                }
            }
            Section {
                Button(role: .destructive) { confirmingStop = true } label: {
                    Text("Stop sharing to this chat", bundle: .module)
                }
                .accessibilityIdentifier("lifeshare-stop-chat")
                if !model.rule(for: room).isDefault {
                    Button(String(localized: "Reset to default", bundle: .module)) { Task { await model.resetRule(for: room) } }
                }
            } footer: {
                Text("Stopping affects only what you share from now on. Messages already sent stay in the chat.", bundle: .module)
            }
        }
        .navigationTitle(model.roomName(room))
        .navigationBarTitleDisplayMode(.inline)
        .alert(String(localized: "Stop sharing to this chat?", bundle: .module), isPresented: $confirmingStop) {
            Button(String(localized: "Stop Sharing", bundle: .module), role: .destructive) { Task { await model.stopSharing(in: room) } }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("Nothing more will be shared here, by hand or automatically. Messages already sent stay in the chat.", bundle: .module)
        }
    }
}
