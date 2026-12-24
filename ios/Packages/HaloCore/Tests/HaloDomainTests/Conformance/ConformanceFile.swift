import Foundation
import Testing

/// The files in docs/conformance hold inputs and the results every Halo client must give for them. The iOS suites own them and the
/// web client checks the same files. After a deliberate rule change, write them again with
/// `HALO_WRITE_VECTORS=1 swift test --package-path ios/Packages/HaloCore --filter Conformance`.
enum ConformanceFile {
    /// Checks that the committed `name` holds exactly `vectors`, one per line so a changed case is a one-line diff.
    static func check(_ name: String, _ vectors: [[String: Any]]) throws {
        let names = vectors.compactMap { $0["name"] as? String }
        #expect(names.count == vectors.count && Set(names).count == names.count, "every case needs a name of its own")
        let lines = try vectors.map { vector in
            String(decoding: try JSONSerialization.data(withJSONObject: vector, options: [.sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
        }
        let data = Data(("[\n" + lines.joined(separator: ",\n") + "\n]\n").utf8)
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<7 { root.deleteLastPathComponent() }
        let file = root.appendingPathComponent("docs/conformance/\(name)")
        if ProcessInfo.processInfo.environment["HALO_WRITE_VECTORS"] == "1" { try data.write(to: file) }
        // Compared as values: Foundation lays out JSON slightly differently on Linux.
        let committed = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? NSArray
        let current = try JSONSerialization.jsonObject(with: data) as? NSArray
        #expect(committed == current, "docs/conformance/\(name) no longer matches this client")
    }

    /// `object` without its nil values, which the files leave out.
    static func object(_ object: [String: Any?]) -> [String: Any] { object.compactMapValues { $0 } }
}
