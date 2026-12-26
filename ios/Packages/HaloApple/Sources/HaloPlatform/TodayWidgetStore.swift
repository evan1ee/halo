import Foundation
import HaloDomain
import WidgetKit

/// `TodayWidgetPort` over two files in the App Group. The titles have the protection of the search index they come from
/// (`complete`: unreadable while the phone is locked); the record is readable after the first unlock, like the unread counts.
public struct TodayWidgetStore: TodayWidgetPort {
    public static let widgetKind = "one.mbm.halo.widget.today"

    private let directory: URL

    public init(directory: URL) { self.directory = directory }

    /// The default location: inside the App Group container, else Application Support.
    public static func defaultDirectory(bundle: Bundle = .main) -> URL {
        HaloShared.shareInboxDirectory(bundle: bundle).deletingLastPathComponent().appendingPathComponent("today-widget", isDirectory: true)
    }

    private var recordFile: URL { directory.appendingPathComponent("record.json") }
    private var titlesFile: URL { directory.appendingPathComponent("titles.json") }

    public func record() -> TodayWidgetRecord? { read(recordFile) }
    public func titles() -> TodayWidgetTitles? { read(titlesFile) }

    public func save(_ record: TodayWidgetRecord) { _ = write(record, to: recordFile, protection: .completeFileProtectionUntilFirstUserAuthentication) }
    public func save(_ titles: TodayWidgetTitles) -> Bool { write(titles, to: titlesFile, protection: .completeFileProtection) }

    public func removeTitles() { try? FileManager.default.removeItem(at: titlesFile) }
    public func clear() { try? FileManager.default.removeItem(at: directory) }
    public func reload() { WidgetCenter.shared.reloadTimelines(ofKind: Self.widgetKind) }

    private func read<Value: Decodable>(_ file: URL) -> Value? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func write(_ value: some Encodable, to file: URL, protection: Data.WritingOptions) -> Bool {
        do {
            if !FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                // On the folder: an atomic write replaces a file together with its flag.
                var folder = directory, values = URLResourceValues()
                values.isExcludedFromBackup = true
                try folder.setResourceValues(values)
            }
            try JSONEncoder().encode(value).write(to: file, options: [.atomic, protection])
            return true
        } catch {
            return false
        }
    }
}
