#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

// Lucky Wheel: the card in the chat, the spin sheet and the composer.
// The result of a spin is never chosen here: it is drawn from the spin's server-assigned event ID (`WheelModule.draw`), so the
// wheel spins while the spin is on its way and lands once the spin is in the timeline.

enum WheelText {
    static func segments(_ state: WheelModule.State) -> [LuckyWheelSegment] {
        state.items.map { LuckyWheelSegment(id: $0.id, label: $0.label, weight: $0.weight, isLose: $0.isLose) }
    }

    static func plays(_ maxPlays: Int?) -> String {
        guard let maxPlays else { return String(localized: "Unlimited spins", bundle: .module) }
        return maxPlays == 1 ? String(localized: "1 spin each", bundle: .module) : String(localized: "\(maxPlays) spins each", bundle: .module)
    }

    @MainActor static func remaining(_ state: WheelModule.State, me: UserID?) -> String? {
        guard let me, let left = state.remaining(for: me), let limit = state.maxPlays else { return nil }
        if left == 0 { return String(localized: "No spins left", bundle: .module) }
        return String(localized: "Spins left: \(left) of \(limit)", bundle: .module)
    }

    @MainActor static func result(_ spin: WheelModule.Spin, in state: WheelModule.State, model: TimelineViewModel) -> String {
        let label = state.item(spin.itemID)?.label ?? ""
        let isLose = state.item(spin.itemID)?.isLose ?? false
        if spin.user == model.interactive.ownUserID {
            return isLose ? String(localized: "You got “\(label)”", bundle: .module) : String(localized: "You won “\(label)”", bundle: .module)
        }
        let name = ListText.name(spin.user, in: model)
        return isLose ? String(localized: "\(name) got “\(label)”", bundle: .module) : String(localized: "\(name) won “\(label)”", bundle: .module)
    }

    static func percent(_ item: WheelModule.Item, in items: [WheelModule.Item]) -> String {
        WheelModule.percentText(item.weight, of: items.reduce(0) { $0 + $1.weight }) + "%"
    }
}

/// The wheel in its bubble: collapsed shows the Sleep-card-style header (orange wheel badge, title, subtitle, top-right
/// chevron) with a compact resting wheel and latest status; tapping the chevron (or collapsed card) expands inline to show the
/// large labeled wheel with the Spin button in its hub, result banner, chances and everyone's results — no modal sheet.
struct WheelCardView: View {
    let root: EventID?
    let state: WheelModule.State
    let model: TimelineViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isExpanded = false
    @State private var showsAllResults = false
    @State private var motion = LuckyWheelMotion()
    /// The reader's spin being waited for or landing.
    @State private var spinning: String?
    /// The result shown under the wheel once it stops.
    @State private var shown: WheelModule.Spin?
    @State private var stalled = false
    @State private var feedback = LuckyWheelFeedback()
    @State private var tapCount = 0
    @State private var prepared = false

    private var me: UserID? { model.interactive.ownUserID }
    private var latest: WheelModule.Spin? { state.spins.last }
    private var left: Int? { me.flatMap { state.remaining(for: $0) } }
    private var noneLeft: Bool { left == 0 }
    private var busy: Bool { spinning != nil }

    private var wheelToneColor: Color {
        FeatureIconTone.orange.foregroundColor(
            dark: colorScheme == .dark,
            highContrast: colorSchemeContrast == .increased
        )
    }

    /// The hub is white in both appearances, like the wheel's rim: the light tone is the one that reads on it.
    private var hubInk: Color {
        FeatureIconTone.orange.foregroundColor(dark: false, highContrast: colorSchemeContrast == .increased)
    }

    private var subtitle: String {
        String(localized: "\(state.items.count) prizes", bundle: .module) + " · " + WheelText.plays(state.maxPlays)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            header
            if isExpanded {
                expandedBody
                    .transition(HaloMotion.fade)
            } else {
                collapsedBody
            }
        }
        .frame(minWidth: 240, maxWidth: dynamicTypeSize.isAccessibilitySize ? 320 : 300, alignment: .leading)
        .contentShape(.rect)
        .onTapGesture {
            if !isExpanded { toggleExpanded() }
        }
        .haloFeedback(.swipeThreshold, trigger: tapCount)
        .onChange(of: isExpanded) { _, expanded in
            if expanded { prepare(state) }
        }
        .onChange(of: state) { _, new in
            resolve(in: new)
        }
        .task(id: spinning) {
            // A spin that was sent but hasn't come back (sync is behind): stop the wheel and say so; it lands when it arrives.
            guard spinning != nil else { return }
            try? await Task.sleep(for: .seconds(20))  // cancelled when the spin lands
            guard !Task.isCancelled, case .spinning = motion.phase else { return }
            motion.stop(at: .now)
            stalled = true
        }
        .onDisappear { feedback.stop() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wheel-card")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: HaloSpacing.s) {
            FeatureIconBadge(.luckyWheel, tone: .orange, size: 36)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(state.title)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // The tap-to-expand gestures are a shortcut for touch; the chevron is the control. Without this the texts
            // under them count as tap targets far smaller than 44 pt.
            .accessibilityRespondsToUserInteraction(false)
            Spacer(minLength: HaloSpacing.xs)
            Button {
                toggleExpanded()
            } label: {
                Image(systemName: "chevron.down")
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .frame(width: 32, height: 32)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .accessibilityLabel(isExpanded ? String(localized: "Show less", bundle: .module) : String(localized: "Show more", bundle: .module))
            .accessibilityIdentifier("wheel-open")
        }
        .contentShape(.rect)
        .onTapGesture { toggleExpanded() }
    }

    private var collapsedBody: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            if let description = state.description {
                Text(description)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                    .lineLimit(2)
                    .accessibilityRespondsToUserInteraction(false)
            }
            HStack(spacing: HaloSpacing.m) {
                LuckyWheelView(segments: WheelText.segments(state), angle: restingAngle, showsLabels: false)
                    .frame(width: 80, height: 80)
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    if let text = WheelText.remaining(state, me: me) {
                        Text(text)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(noneLeft ? HaloColor.textSecondary : wheelToneColor)
                            .accessibilityRespondsToUserInteraction(false)
                            .accessibilityIdentifier("wheel-remaining")
                    } else {
                        Text(WheelText.plays(state.maxPlays))
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(wheelToneColor)
                            .accessibilityRespondsToUserInteraction(false)
                            .accessibilityIdentifier("wheel-remaining")
                    }
                    if let latest {
                        Text(WheelText.result(latest, in: state, model: model))
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.textPrimary)
                            .lineLimit(2)
                            .accessibilityRespondsToUserInteraction(false)
                            .accessibilityIdentifier("wheel-latest")
                    }
                }
            }
        }
    }

    private var expandedBody: some View {
        VStack(spacing: HaloSpacing.m) {
            if let description = state.description {
                Text(description)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            SwiftUI.TimelineView(AnimationTimelineSchedule(paused: !motion.isMoving)) { context in
                LuckyWheelView(
                    segments: WheelText.segments(state),
                    angle: motion.angle(at: context.date),
                    highlighted: busy ? nil : shown?.itemID
                )
            }
            .frame(maxWidth: 236)
            .accessibilityIdentifier("wheel-big")
            // Nothing around the wheel appears or goes away with a spin (the result's line is held from the start), so
            // the card keeps its height and the chat doesn't jump.
            .overlay { if !noneLeft || busy { hubButton } }
            .padding(.top, HaloSpacing.xs)

            resultLine(state)

            if noneLeft {
                Text("No spins left", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityIdentifier("wheel-remaining")
            } else {
                if let text = WheelText.remaining(state, me: me) {
                    Text(text)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                        .accessibilityIdentifier("wheel-remaining")
                } else {
                    Text(WheelText.plays(state.maxPlays))
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                        .accessibilityIdentifier("wheel-remaining")
                }
            }

            if let root, let error = model.interactive.listError[root] {
                Text(error)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.danger)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("wheel-error")
            }
            if stalled {
                Text("Your spin was sent. Its result shows as soon as the chat catches up.", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                    .multilineTextAlignment(.center)
            }

            Divider()
            chances(state)
            history(state)
        }
    }

    /// The wheel's hub is the Spin button. It sits over the wheel and doesn't turn with it.
    private var hubButton: some View {
        Button {
            tapCount += 1
            start()
        } label: {
            // A picture only; the button's accessibility label says "Spin".
            Image(systemName: "play.fill")
                .accessibilityHidden(true)
                .font(HaloTypography.title)
                .foregroundStyle(hubInk)
                // The hub is a fixed circle on the wheel, so the triangle stops growing before it leaves it.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 52, height: 52)
                .background(Circle().fill(HaloColor.mediaOverlayForeground).shadow(color: HaloColor.mediaBackdrop.opacity(0.25), radius: 3, y: 1))
                .contentShape(.circle)
        }
        .buttonStyle(ScrollFriendlyTapButtonStyle())
        .disabled(busy || me == nil || root == nil)
        // While it turns, the button gets out of the way and the wheel's own centre circle shows.
        .opacity(busy ? 0 : 1)
        .accessibilityLabel(buttonTitle)
        .accessibilityIdentifier("wheel-spin")
    }

    private func toggleExpanded() {
        guard !busy else { return }
        HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) {
            isExpanded.toggle()
        }
    }

    private var buttonTitle: String {
        if busy { return String(localized: "Spinning…", bundle: .module) }
        return shown == nil ? String(localized: "Spin", bundle: .module) : String(localized: "Spin again", bundle: .module)
    }

    /// What the reader got, on one line under the wheel; blank but as tall until the wheel stops.
    @ViewBuilder private func resultLine(_ state: WheelModule.State) -> some View {
        if let shown, spinning == nil, let item = state.item(shown.itemID) {
            Text(WheelText.result(shown, in: state, model: model))
                .font(HaloTypography.headline)
                .foregroundStyle(item.isLose ? HaloColor.textSecondary : HaloColor.success)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .transition(HaloMotion.fade)
                .accessibilityIdentifier("wheel-result")
        } else {
            Text(verbatim: " ")
                .font(HaloTypography.headline)
                .accessibilityHidden(true)
        }
    }

    private func chances(_ state: WheelModule.State) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            Text("Chances", bundle: .module)
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textSecondary)
                .textCase(.uppercase)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(state.items.enumerated()), id: \.element.id) { index, item in
                HStack(spacing: HaloSpacing.s) {
                    Circle()
                        .fill(LuckyWheelView.color(for: index, of: WheelText.segments(state)))
                        .frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                    Text(item.label).font(HaloTypography.meta).foregroundStyle(HaloColor.textPrimary)
                    Spacer(minLength: HaloSpacing.s)
                    Text(WheelText.percent(item, in: state.items))
                        .font(HaloTypography.caption.monospacedDigit())
                        .foregroundStyle(HaloColor.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func history(_ state: WheelModule.State) -> some View {
        // Spins still landing on this card aren't listed yet, so the list doesn't give the result away.
        let listed = state.spins.filter { $0.opID != spinning }
        if !listed.isEmpty || !noneLeft || busy {
            Divider()
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                Text("Results", bundle: .module)
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
                    .textCase(.uppercase)
                    .accessibilityAddTraits(.isHeader)
                if listed.isEmpty {
                    Text("No results yet", bundle: .module)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                // The "… ago" words age on their own; `min` keeps a server clock that runs ahead from reading "in 2 seconds".
                SwiftUI.TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                        ForEach(listed.suffix(showsAllResults ? 30 : Self.latestResults).reversed()) { spin in
                            HStack {
                                Text(WheelText.result(spin, in: state, model: model))
                                    .font(HaloTypography.meta)
                                    .foregroundStyle(HaloColor.textPrimary)
                                Spacer(minLength: HaloSpacing.s)
                                Text(verbatim: min(Date(timeIntervalSince1970: Double(spin.timestamp) / 1_000), context.date)
                                    .formatted(.relative(presentation: .named)))
                                    .font(HaloTypography.caption)
                                    .foregroundStyle(HaloColor.textSecondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if listed.count > Self.latestResults { moreResultsButton }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("wheel-history")
        }
    }

    private static let latestResults = 3

    /// "⋯" under the latest results opens the rest in the card; a chevron folds them away again.
    private var moreResultsButton: some View {
        Button {
            HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) { showsAllResults.toggle() }
        } label: {
            Image(systemName: showsAllResults ? "chevron.up" : "ellipsis")
                .font(HaloTypography.headline)
                .foregroundStyle(HaloColor.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 32)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showsAllResults ? String(localized: "Show fewer results", bundle: .module)
                                            : String(localized: "Show all results", bundle: .module))
        .accessibilityIdentifier("wheel-more-results")
    }

    // MARK: Spinning

    private var restingAngle: Double {
        guard let latest, let index = state.items.firstIndex(where: { $0.id == latest.itemID }) else { return 0 }
        var resting = LuckyWheelMotion()
        resting.rest(on: LuckyWheelGeometry.pointerAngle(index: index, offset: latest.offset, in: WheelText.segments(state)))
        return resting.angle(at: .now)
    }

    /// Rests on the reader's latest result; picks up a spin of theirs that is still on its way.
    private func prepare(_ state: WheelModule.State) {
        guard !prepared else { return }
        prepared = true
        if let me, let last = state.spins.last(where: { $0.user == me }) {
            rest(on: last, in: state)
            shown = last
        } else if let last = state.spins.last {
            rest(on: last, in: state)
        }
        if let root, let waiting = model.interactive.pending[root]?.last(where: { $0.op == WheelModule.Op.spin.rawValue && $0.failure == nil }) {
            spinning = waiting.opID
            motion.spin(at: .now)
        }
    }

    private func start() {
        guard let root, spinning == nil else { return }
        stalled = false
        shown = nil
        feedback.stop()
        if !reduceMotion { motion.spin(at: .now) }
        spinning = ""  // busy until the coordinator gives the spin's op_id
        Task {
            if let opID = await model.interactive.spin(wheel: root) {
                spinning = opID
                resolve(in: state)  // it may already be in the timeline
            } else {
                motion.stop(at: .now)
                spinning = nil
            }
        }
    }

    /// The reader's spin is in the timeline: land on its drawn slice. A spin past the limit won nothing: stop.
    private func resolve(in state: WheelModule.State) {
        guard let opID = spinning, !opID.isEmpty else { return }
        if state.rejectedOpIDs.contains(opID) {
            motion.stop(at: .now)
            spinning = nil
            return
        }
        guard let spin = state.spin(opID: opID), let index = state.items.firstIndex(where: { $0.id == spin.itemID }) else { return }
        let segments = WheelText.segments(state)
        let target = LuckyWheelGeometry.pointerAngle(index: index, offset: spin.offset, in: segments)
        let won = !state.items[index].isLose
        let sound = model.preferences?.effectSound ?? true, haptics = model.preferences?.effectHaptics ?? true
        stalled = false
        if reduceMotion {
            motion.rest(on: target)
            finish(spin)
            Task { await feedback.play(ticks: [], duration: 0, won: won, sound: sound, haptics: haptics) }
            return
        }
        let duration = motion.land(on: target, at: .now)
        let ticks = motion.tickTimes(edges: LuckyWheelGeometry.spans(segments).map(\.start))
        Task { await feedback.play(ticks: ticks, duration: duration, won: won, sound: sound, haptics: haptics) }
        Task {
            try? await Task.sleep(for: .seconds(duration))  // the result shows when the wheel stops
            motion.rest(on: target)
            finish(spin)
        }
    }

    private func rest(on spin: WheelModule.Spin, in state: WheelModule.State) {
        guard let index = state.items.firstIndex(where: { $0.id == spin.itemID }) else { return }
        motion.rest(on: LuckyWheelGeometry.pointerAngle(index: index, offset: spin.offset, in: WheelText.segments(state)))
    }

    private func finish(_ spin: WheelModule.Spin) {
        HaloMotion.animate(HaloMotion.snappy(reduceMotion: reduceMotion)) {
            shown = spin
            spinning = nil
        }
    }
}

/// Creates a wheel: name, optional rules, items with their chances (equal by default; any positive weight), the play limit.
struct WheelComposer: View {
    private struct Draft: Identifiable, Equatable {
        let id = UUID()
        var label = ""
        var weight = 1
        var lose = false
    }

    let model: TimelineViewModel
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var details = ""
    @State private var items = [Draft(), Draft(), Draft(), Draft()]
    @State private var unlimited = false
    @State private var maxPlays = 1
    @State private var sending = false

    private var filled: [Draft] { items.filter { !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
    private var totalWeight: Int { filled.reduce(0) { $0 + $1.weight } }
    private var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= WheelModule.maximumTitleLength
            && details.count <= WheelModule.maximumDescriptionLength
            && WheelModule.itemCountRange.contains(filled.count)
            && filled.allSatisfy { $0.label.count <= WheelModule.maximumLabelLength && WheelModule.weightRange.contains($0.weight) }
    }
    private var equalChances: Bool { Set(items.map(\.weight)).count <= 1 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Wheel name", bundle: .module), text: $title)
                        .accessibilityIdentifier("wheel-title")
                    TextField(String(localized: "Rules or description (optional)", bundle: .module), text: $details, axis: .vertical)
                        .lineLimit(1...4)
                        .accessibilityIdentifier("wheel-description")
                }

                Section {
                    ForEach($items) { $item in
                        itemRow($item)
                    }
                    .onDelete { offsets in
                        items.remove(atOffsets: offsets)
                        while items.count < 2 { items.append(Draft()) }
                    }
                    .onMove { from, to in items.move(fromOffsets: from, toOffset: to) }
                    if items.count < WheelModule.itemCountRange.upperBound {
                        Button {
                            items.append(Draft(weight: equalChances ? (items.first?.weight ?? 1) : 1))
                        } label: {
                            Label(String(localized: "Add an item", bundle: .module), systemImage: "plus.circle.fill")
                        }
                        .accessibilityIdentifier("wheel-add-item")
                    }
                } header: {
                    HStack {
                        Text("Items and chances", bundle: .module)
                        Spacer()
                        if !equalChances {
                            Button(String(localized: "Make equal", bundle: .module)) {
                                for index in items.indices { items[index].weight = 1 }
                            }
                            .font(HaloTypography.caption)
                            .textCase(nil)
                            .accessibilityIdentifier("wheel-equal")
                        }
                    }
                } footer: {
                    Text("Every item has the same chance unless you change its weight: an item with weight 2 is twice as likely as one with weight 1. Swipe an item to remove it or mark it as no prize.", bundle: .module)
                }

                Section {
                    Toggle(String(localized: "Unlimited spins", bundle: .module), isOn: $unlimited)
                        .accessibilityIdentifier("wheel-unlimited")
                    if !unlimited {
                        Stepper(value: $maxPlays, in: WheelModule.maxPlaysRange) {
                            Text(maxPlays == 1 ? String(localized: "1 spin per person", bundle: .module)
                                               : String(localized: "\(maxPlays) spins per person", bundle: .module))
                        }
                        .accessibilityIdentifier("wheel-max-plays")
                    }
                } header: {
                    Text("Spins", bundle: .module)
                } footer: {
                    Text("Results are drawn from the spin's message as the server records it, so nobody, you included, can pick a result, and every phone shows the same one.", bundle: .module)
                }

                if let error = model.interactive.sendError {
                    Text(error).foregroundStyle(HaloColor.danger).accessibilityIdentifier("interactive-error")
                }
            }
            .navigationTitle(String(localized: "New Lucky Wheel", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Send", bundle: .module)) {
                        sending = true
                        Task {
                            let sent = await model.interactive.createWheel(
                                title: title, description: details,
                                items: filled.map { (label: $0.label, weight: $0.weight, lose: $0.lose) },
                                maxPlays: unlimited ? nil : maxPlays)
                            sending = false
                            if sent {
                                dismiss()
                                onSent()
                            }
                        }
                    }
                    .disabled(!isValid || sending)
                    .accessibilityIdentifier("wheel-send")
                }
            }
        }
    }

    private func itemRow(_ item: Binding<Draft>) -> some View {
        let index = items.firstIndex { $0.id == item.wrappedValue.id } ?? 0
        let filledItem = !item.wrappedValue.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: HaloSpacing.s) {
            Circle()
                .fill(item.wrappedValue.lose ? HaloColor.textSecondary : LuckyWheelView.palette[index % LuckyWheelView.palette.count])
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                TextField(String(localized: "Item \(index + 1)", bundle: .module), text: item.label)
                    .accessibilityIdentifier("wheel-item-\(index)")
                if item.wrappedValue.lose {
                    Text("No prize", bundle: .module).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
                }
            }
            Spacer(minLength: HaloSpacing.xs)
            Text(filledItem && totalWeight > 0 ? WheelModule.percentText(item.wrappedValue.weight, of: totalWeight) + "%" : "–")
                .font(HaloTypography.caption.monospacedDigit())
                .foregroundStyle(HaloColor.textSecondary)
                .frame(minWidth: 40, alignment: .trailing)
                .accessibilityIdentifier("wheel-item-percent-\(index)")
            TextField(String(localized: "Weight", bundle: .module), value: item.weight, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .frame(width: 52)
                .padding(.vertical, HaloSpacing.xxs)
                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous))
                .onChange(of: item.wrappedValue.weight) { _, weight in
                    let clamped = min(max(weight, WheelModule.weightRange.lowerBound), WheelModule.weightRange.upperBound)
                    if clamped != weight { item.wrappedValue.weight = clamped }
                }
                .accessibilityLabel(String(localized: "Weight of item \(index + 1)", bundle: .module))
                .accessibilityIdentifier("wheel-item-weight-\(index)")
        }
        .swipeActions(edge: .leading) {
            Button(item.wrappedValue.lose ? String(localized: "Prize", bundle: .module) : String(localized: "No prize", bundle: .module)) {
                item.wrappedValue.lose.toggle()
            }
            .tint(HaloColor.textSecondary)
        }
    }
}
#endif
