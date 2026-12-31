import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import HaloLifeRendering
import MapKit
import SwiftUI

/// Preview before sending: the exact card the chat will get, what to leave out, the chat, and who can read it.
struct LifeShareComposeSheet: View {
    @Bindable var model: LifeShareViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        NavigationStack {
            if let draft = model.draft {
                HaloGroupedForm {
                    if let notice = model.notice, notice.kind == .failure {
                        Section {
                            HaloBanner(
                                tone: .danger,
                                icon: "exclamationmark.triangle.fill",
                                message: notice.text,
                                onDismiss: { model.notice = nil }
                            )
                            .listRowInsets(EdgeInsets())
                        }
                    }
                    Section {
                        preview(draft)
                            .listRowInsets(EdgeInsets(top: HaloSpacing.m, leading: HaloSpacing.m, bottom: HaloSpacing.m, trailing: HaloSpacing.m))
                    } header: {
                        Text("What they'll see", bundle: .module)
                    } footer: {
                        if case .snapshot = draft.item {
                            Text("Chats show this as a card in Halo, and as one line of text in other Matrix apps.", bundle: .module)
                        }
                    }
                    if draft.offersScore {
                        scoreSection(draft)
                    }
                    if draft.offersStagesSwitch || draft.offersHeartRateSwitch {
                        Section {
                            if draft.offersStagesSwitch {
                                Toggle(String(localized: "Include sleep stage timeline", bundle: .module), isOn: binding(\.includesStages))
                            }
                            if draft.offersHeartRateSwitch {
                                Toggle(String(localized: "Include average heart rate", bundle: .module), isOn: binding(\.includesHeartRate))
                            }
                        }
                    }
                    if model.targetRoom != nil {
                        // Opened from a chat: no choice to make, just where it goes and who can read it.
                        Section {
                            if let room = draft.room {
                                roomRow(room, selected: false)
                                    .accessibilityIdentifier("lifeshare-room-\(room.name)")
                            } else {
                                Text("This chat doesn't receive this. Check Daylog settings.", bundle: .module)
                                    .foregroundStyle(HaloColor.textSecondary)
                            }
                        } header: {
                            Text("To", bundle: .module)
                        } footer: {
                            if let room = draft.room { privacyNote(room) }
                        }
                    } else {
                        Section {
                            ForEach(filtered(model.eligibleRooms(for: draft))) { room in
                                Button { model.draft?.room = room } label: { roomRow(room, selected: draft.room == room) }
                                    .accessibilityAddTraits(draft.room == room ? .isSelected : [])
                                    .accessibilityIdentifier("lifeshare-room-\(room.name)")
                            }
                            if model.eligibleRooms(for: draft).isEmpty {
                                Text("No chat can receive this. Check Daylog settings.", bundle: .module)
                                    .foregroundStyle(HaloColor.textSecondary)
                            } else if filtered(model.eligibleRooms(for: draft)).isEmpty {
                                Text("No matching chats.", bundle: .module)
                                    .foregroundStyle(HaloColor.textSecondary)
                            }
                        } header: {
                            Text("Share to", bundle: .module)
                        } footer: {
                            if let room = draft.room { privacyNote(room) }
                        }
                    }
                }
                .modifier(ChatSearch(text: $search, enabled: model.targetRoom == nil))
                .scrollDismissesKeyboard(.interactively)
                .haloFeedback(.failure, trigger: model.notice?.id)
                .navigationTitle(Text("Share", bundle: .module))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button(String(localized: "Done", bundle: .module)) {
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        }
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Cancel", bundle: .module)) { model.draft = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            Task { await model.send() }
                        } label: {
                            if model.isSending { ProgressView() } else { Text("Send", bundle: .module).bold() }
                        }
                        .disabled(draft.room == nil || model.isSending)
                        .accessibilityIdentifier("lifeshare-send")
                    }
                }
                .interactiveDismissDisabled(model.isSending)
            }
        }
        .presentationDetents([.large])
    }

    @ViewBuilder
    private func preview(_ draft: LifeShareViewModel.Draft) -> some View {
        switch draft.item {
        case .snapshot:
            if let snapshot = draft.preview { LifeCardView(content: .snapshot(snapshot), isOwn: true).frame(maxWidth: .infinity) }
        case .location(let location):
            let center = CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)
            VStack(alignment: .leading, spacing: HaloSpacing.s) {
                Map(initialPosition: .region(MKCoordinateRegion(center: center, latitudinalMeters: 600, longitudinalMeters: 600)),
                    interactionModes: []) {
                    Marker(String(localized: "You", bundle: .module), coordinate: center)
                }
                .frame(height: 180)
                .clipShape(RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                Text("Your current location, as a map in the chat. It isn't updated after you send it.", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func roomRow(_ room: LifeShareRoom, selected: Bool) -> some View {
        HStack(spacing: HaloSpacing.m) {
            Image(systemName: room.isDirect ? "person.fill" : "person.2.fill")
                .foregroundStyle(HaloColor.textSecondary)
                .frame(width: 24)
            Text(room.name).foregroundStyle(HaloColor.textPrimary).lineLimit(1)
            if !room.isEncrypted {
                Image(systemName: "lock.open")
                    .foregroundStyle(HaloColor.warning)
                    .accessibilityLabel(Text("Not encrypted", bundle: .module))
            }
            Spacer(minLength: HaloSpacing.s)
            if selected { Image(systemName: "checkmark").foregroundStyle(HaloColor.accent).fontWeight(.semibold) }
        }
        .contentShape(.rect)
    }

    /// Sleep score: Halo's calculation by default; Apple's own number, which apps can't read, typed in to replace it.
    @ViewBuilder private func scoreSection(_ draft: LifeShareViewModel.Draft) -> some View {
        Section {
            Toggle(String(localized: "Include sleep score", bundle: .module), isOn: binding(\.includesScore))
                .accessibilityIdentifier("lifeshare-score-include")
            if draft.includesScore {
                LabeledContent {
                    TextField(String(localized: "Optional", bundle: .module), value: appleScore, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 96)
                        .accessibilityIdentifier("lifeshare-score-apple")
                } label: {
                    Text("Score from Apple Health", bundle: .module)
                }
            }
        } header: {
            Text("Sleep score", bundle: .module)
        } footer: {
            if !draft.includesScore {
                EmptyView()
            } else if draft.appleScore != nil {
                Text("Shown as “From Apple Health”. Use a number from 0 to 100.", bundle: .module)
            } else if let halo = draft.haloScore {
                Text("""
                    Halo's score is \(halo.value), calculated from what Health recorded: duration, bedtime and interruptions. \
                    Apps can't read Apple's own score; type it here to share that instead.
                    """, bundle: .module)
            } else {
                Text("""
                    Halo needs recorded awake periods and at least three earlier nights to calculate a score. \
                    You can type Apple's score from the Health app.
                    """, bundle: .module)
            }
        }
    }

    private var appleScore: Binding<Int?> {
        Binding(
            get: { model.draft?.appleScore },
            set: { value in model.draft?.appleScore = value.map { min(max($0, SleepScore.range.lowerBound), SleepScore.range.upperBound) } }
        )
    }

    private func privacyNote(_ room: LifeShareRoom) -> some View {
        room.isEncrypted
            ? Text("End-to-end encrypted: only the people in \(room.name) can read it. Sending can't be undone for them.", bundle: .module)
            : Text("\(room.name) isn't encrypted: its server can read what you share. Sending can't be undone for the people in it.", bundle: .module)
    }

    private func filtered(_ rooms: [LifeShareRoom]) -> [LifeShareRoom] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return query.isEmpty ? rooms : rooms.filter { $0.name.localizedStandardContains(query) }
    }

    private func binding(_ keyPath: WritableKeyPath<LifeShareViewModel.Draft, Bool>) -> Binding<Bool> {
        Binding(
            get: { model.draft?[keyPath: keyPath] ?? true },
            set: { model.draft?[keyPath: keyPath] = $0 }
        )
    }
}

/// Chat search, only when there is a choice: opened from a chat, the sheet offers that chat alone.
private struct ChatSearch: ViewModifier {
    @Binding var text: String
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always),
                               prompt: Text("Search chats", bundle: .module))
        } else {
            content
        }
    }
}
