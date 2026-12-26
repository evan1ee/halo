import HaloDomain
import HaloPlatform
import SwiftUI
import WidgetKit

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: TodayWidgetSnapshot
}

/// What is due today, from the copy the app keeps for it. With App Lock on a widget can't authenticate, so the titles aren't even
/// read; without the setting there are none.
struct TodayProvider: TimelineProvider {
    private func entries(from now: Date = Date()) -> [TodayEntry] {
        let store = TodayWidgetStore(directory: TodayWidgetStore.defaultDirectory())
        let locked = AppLockSharedFlag(suiteName: "group.\(HaloShared.namespace())").isEnabled
        let record = store.record(), titles = locked ? nil : store.titles()
        return TodayWidgetSnapshot.moments(for: record, from: now).map { date in
            TodayEntry(date: date, snapshot: TodayWidgetSnapshot(record: record, titles: titles, appLockEnabled: locked, now: date))
        }
    }

    func placeholder(in context: Context) -> TodayEntry {
        let now = Date(), today = DueDay(now)
        let samples = [
            (today.adding(days: -1), String(localized: "Pay the electricity bill")),
            (today, String(localized: "Buy milk")),
            (today, String(localized: "Book train tickets")),
        ]
        let record = TodayWidgetRecord(
            account: "", todoDays: samples.map(\.0.wire), reminders: [now.addingTimeInterval(3_600)], wantsTitles: true, titlesRevision: "sample", updatedAt: now)
        let titles = TodayWidgetTitles(revision: "sample", items: samples.map { .init(day: $0.0.wire, text: $0.1) })
        return TodayEntry(date: now, snapshot: TodayWidgetSnapshot(record: record, titles: titles, appLockEnabled: false, now: now))
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entries().first ?? placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        completion(Timeline(entries: entries(), policy: .atEnd))
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodayWidgetStore.widgetKind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(WidgetLink.today)
        }
        .configurationDisplayName("Today")
        .description("To-dos and reminders that are due. Turn on \"To-dos in widgets\" in Halo's settings to see what they say.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family

    private var snapshot: TodayWidgetSnapshot { entry.snapshot }

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "checklist").font(.caption2)
                    Text(snapshot.countText).font(.headline).minimumScaleFactor(0.6).privacySensitive()
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(snapshot.summary)
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label("Today", systemImage: "checklist").font(.caption)
                Text(snapshot.summary).font(.headline).privacySensitive()
                if snapshot.isStale { staleness } else { reminder }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Text(snapshot.summary).privacySensitive()
        case .systemSmall: small
        case .systemMedium: list(limit: 3)
        default: list(limit: TodayWidgetTitles.limit)
        }
    }

    private var header: some View { Label("Today", systemImage: "checklist").font(.caption).foregroundStyle(.secondary) }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            Spacer(minLength: 0)
            Text(snapshot.countText).font(.system(.largeTitle, design: .rounded, weight: .bold)).privacySensitive()
                .accessibilityHidden(true)
            Text(snapshot.summary).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            if let first = snapshot.rows.first {
                Text(first.text).font(.footnote).lineLimit(1).privacySensitive()
            } else {
                reminder
            }
            staleness
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func list(limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                header
                Spacer()
                if !snapshot.rows.isEmpty {
                    Text(snapshot.countText).font(.caption.bold()).monospacedDigit().privacySensitive()
                        .accessibilityLabel(snapshot.summary)
                }
            }
            if snapshot.rows.isEmpty {
                Text(snapshot.summary).font(.headline).privacySensitive()
                hint
            } else {
                ForEach(snapshot.rows.prefix(limit)) { row in
                    HStack(spacing: 6) {
                        // The shape says it too: a widget can be drawn in one colour.
                        Image(systemName: row.isOverdue ? "exclamationmark.circle" : "circle")
                            .foregroundStyle(row.isOverdue ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                            .accessibilityLabel(row.isOverdue ? Text("Overdue") : Text("Due today"))
                        Text(row.text).lineLimit(1).privacySensitive()
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
                let more = snapshot.dueTodoCount - min(limit, snapshot.rows.count)
                if more > 0 { Text("+\(more) more").font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            HStack {
                reminder
                Spacer(minLength: 0)
                staleness
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Why the to-dos aren't listed, when some are due.
    @ViewBuilder private var hint: some View {
        if snapshot.dueTodoCount > 0 {
            switch snapshot.titlesHidden {
            case .byAppLock:
                Label("Hidden by App Lock", systemImage: "lock.fill").font(.caption).foregroundStyle(.secondary)
            case .bySetting:
                Text("Turn on \"To-dos in widgets\" in Halo's settings to see what they say.").font(.caption).foregroundStyle(.secondary)
            case .unavailable:
                Text("Open Halo to see what they say.").font(.caption).foregroundStyle(.secondary)
            case nil:
                EmptyView()
            }
        }
    }

    @ViewBuilder private var reminder: some View {
        if let next = snapshot.nextReminder {
            Label { Text(snapshot.time(next)) } icon: { Image(systemName: "bell") }
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1).privacySensitive()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Next reminder: \(snapshot.time(next))"))
        }
    }

    @ViewBuilder private var staleness: some View {
        if snapshot.isStale, let updated = snapshot.updatedAt {
            Text("As of \(snapshot.time(updated))").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}
