import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// Owns docs/conformance/read_state_v1.json and app_badge_v1.json (web: web/src/domain/__tests__/readStateConformance.test.ts).
@Suite("Read state conformance vectors (shared with Halo Web)")
struct ReadStateConformanceTests {
    // swiftlint:disable:next force_try
    static let room = try! RoomID("!r:x.org")

    @Test("The committed read states are what this policy gives")
    func readStates() throws {
        var inputs = Self.fixed()
        var rng = SeededRandomNumberGenerator(seed: 20_261_224)
        for n in 0..<300 { inputs.append(("generated \(n)", Self.random(&rng))) }
        let reasons = inputs.reduce(into: Set<ReasonCode>()) { $0.formUnion(ReadStatePolicy.evaluate($1.1).reasons) }
        #expect(reasons == Set(ReasonCode.allCases), "a rule without a case")
        try ConformanceFile.check("read_state_v1.json", inputs.map { name, input in
            ["name": name, "input": Self.json(input), "expected": Self.json(ReadStatePolicy.evaluate(input))]
        })
    }

    // MARK: Cases

    static func at(_ second: Int) -> Date { Date(timeIntervalSince1970: Double(second)) }
    // swiftlint:disable:next force_try
    static func id(_ raw: String) -> EventID { try! EventID("$" + raw) }

    static func input(_ membership: Membership = .joined, encrypted: Bool = false, mode: NotificationMode = .allMessages,
                      server: (Int, Int) = (0, 0), sdk: (Int, Int, Int) = (0, 0, 0), marked: Bool = false, latest: LatestEventRef? = nil,
                      intent: Int? = nil, receipt: Int? = nil, intentID: String? = nil, confirmed: Bool = false,
                      notified: [NotifiedRef] = [], carried: Int = 0) -> RoomReadInputs {
        RoomReadInputs(roomID: room, membership: membership, isEncrypted: encrypted,
                       counts: RoomReadCounts(mode: mode, server: ServerCounts(notification: server.0, highlight: server.1),
                                              sdk: SDKCounts(unreadMessages: sdk.0, unreadNotifications: sdk.1, unreadMentions: sdk.2),
                                              isMarkedUnread: marked),
                       latestEvent: latest, localIntent: intent.map(at), receiptReadThrough: receipt.map(at),
                       localIntentEventID: intentID.map(id), localIntentConfirmed: confirmed, unconfirmedNotified: notified, unsyncedCarried: carried)
    }

    static func fixed() -> [(String, RoomReadInputs)] {
        let other = LatestEventRef(timestamp: at(100), senderIsSelf: false, eventID: id("latest"))
        let own = LatestEventRef(timestamp: at(100), senderIsSelf: true)
        let mention = NotifiedRef(timestamp: at(120), isMention: true)
        return [
            ("invite", input(.invited)),
            ("invite in a room read before", input(.invited, latest: other, intent: 50)),
            ("a room the user left", input(.left, server: (3, 1), marked: true, latest: other, intent: 50)),
            ("knocked", input(.knocked, server: (1, 0))),
            ("banned", input(.banned, server: (1, 0))),
            ("read up to the latest event", input(server: (2, 0), latest: other, intent: 100)),
            ("event ID decides over a skewed clock", input(server: (2, 0), latest: other, intent: 10, intentID: "latest")),
            ("event ID decides when the time is unknown", input(server: (2, 0), latest: other, intentID: "latest")),
            ("another event ID at the same time is unread", input(server: (2, 0), latest: other, intent: 100, intentID: "older")),
            ("own latest message", input(server: (2, 0), latest: own)),
            ("own message still sending", input(encrypted: true, sdk: (1, 1, 0), latest: LatestEventRef(timestamp: at(100), senderIsSelf: true, isLocal: true))),
            ("counts after the read position", input(encrypted: true, server: (1, 0), sdk: (1, 1, 0), latest: other, intent: 100, receipt: 100)),
            ("unsent position past the own message", input(encrypted: true, sdk: (2, 2, 0), latest: own, intent: 130, receipt: 90)),
            ("confirmed position the server disagrees with", input(server: (2, 1), latest: other, intent: 100, confirmed: true)),
            ("server says zero", input(sdk: (3, 0, 0), latest: other)),
            ("server says zero for a quiet room", input(mode: .mentionsAndKeywords, sdk: (3, 0, 0), latest: other, intent: 20)),
            ("server counts", input(server: (4, 0), latest: other)),
            ("server mentions", input(mode: .mentionsAndKeywords, server: (4, 2), latest: other)),
            ("encrypted, server blind", input(encrypted: true, mode: .mentionsAndKeywords, sdk: (5, 1, 1), latest: other)),
            ("encrypted, server counts more", input(encrypted: true, server: (5, 0), sdk: (2, 2, 0), latest: other)),
            ("encrypted, only the server counts", input(encrypted: true, server: (5, 0), latest: other)),
            ("a push sync has not delivered", input(latest: other, intent: 100, notified: [mention, NotifiedRef(timestamp: at(121), isMention: false)])),
            ("marked unread while muted", input(mode: .mute, server: (4, 2), marked: true, latest: other)),
            ("muted", input(mode: .mute, server: (4, 2), latest: other)),
            ("carried before the first sync", input(latest: other, carried: 6)),
            ("carried in a mentions room", input(mode: .mentionsAndKeywords, server: (4, 1), latest: other, carried: 3)),
            ("carried in a muted room", input(mode: .mute, latest: other, carried: 3)),
        ]
    }

    /// Small ranges on purpose, so times tie and IDs match often.
    static func random(_ rng: inout SeededRandomNumberGenerator) -> RoomReadInputs {
        func maybe<Value>(_ value: Value) -> Value? { Bool.random(using: &rng) ? value : nil }
        func second() -> Int { Int.random(in: 1...6, using: &rng) }
        func count(_ limit: Int) -> Int { Bool.random(using: &rng) ? Int.random(in: 0...limit, using: &rng) : 0 }
        let modes: [NotificationMode] = [.allMessages, .mentionsAndKeywords, .mute]
        let memberships: [Membership] = [.joined, .joined, .joined, .joined, .joined, .joined, .invited, .left]
        let ids = ["a", "b"]
        let latest = LatestEventRef(timestamp: at(second()), senderIsSelf: Bool.random(using: &rng), isLocal: Bool.random(using: &rng),
                                    eventID: maybe(id(ids[Int.random(in: 0...1, using: &rng)])))
        let notified = (0..<count(2)).map { _ in NotifiedRef(timestamp: at(second()), isMention: Bool.random(using: &rng)) }
        return input(memberships[Int.random(in: 0..<memberships.count, using: &rng)], encrypted: Bool.random(using: &rng),
                     mode: modes[Int.random(in: 0..<modes.count, using: &rng)], server: (count(3), count(2)), sdk: (count(3), count(3), count(2)),
                     marked: count(3) == 3, latest: count(3) == 3 ? nil : latest, intent: maybe(second()), receipt: maybe(second()),
                     intentID: maybe(ids[Int.random(in: 0...1, using: &rng)]), confirmed: Bool.random(using: &rng), notified: notified, carried: count(4))
    }

    // MARK: JSON (times in milliseconds)

    static func milliseconds(_ date: Date?) -> Int? { date.map { Int(($0.timeIntervalSince1970 * 1_000).rounded()) } }

    static func json(_ input: RoomReadInputs) -> [String: Any] {
        let counts = input.counts
        let latest = input.latestEvent.map { latest in
            ConformanceFile.object(["timestamp": milliseconds(latest.timestamp), "senderIsSelf": latest.senderIsSelf, "isLocal": latest.isLocal,
                                    "eventID": latest.eventID?.rawValue])
        }
        let notified: [[String: Any]] = input.unconfirmedNotified.map { ["timestamp": milliseconds($0.timestamp) ?? 0, "isMention": $0.isMention] }
        let countsJSON: [String: Any] = [
            "mode": "\(counts.mode)", "isMarkedUnread": counts.isMarkedUnread,
            "server": ["notification": counts.server.notification, "highlight": counts.server.highlight],
            "sdk": ["unreadMessages": counts.sdk.unreadMessages, "unreadNotifications": counts.sdk.unreadNotifications,
                    "unreadMentions": counts.sdk.unreadMentions],
        ]
        return ConformanceFile.object([
            "roomID": input.roomID.rawValue, "membership": "\(input.membership)", "isEncrypted": input.isEncrypted, "counts": countsJSON,
            "latestEvent": latest, "localIntent": milliseconds(input.localIntent), "receiptReadThrough": milliseconds(input.receiptReadThrough),
            "localIntentEventID": input.localIntentEventID?.rawValue, "localIntentConfirmed": input.localIntentConfirmed,
            "unconfirmedNotified": notified, "unsyncedCarried": input.unsyncedCarried,
        ])
    }

    static func json(_ state: RoomReadState) -> [String: Any] {
        let display: [String: Any] = switch state.display {
        case .none: ["kind": "none"]
        case .dot: ["kind": "dot"]
        case .count(let value): ["kind": "count", "value": value]
        case .mentions(let value): ["kind": "mentions", "value": value]
        }
        return ConformanceFile.object([
            "attention": state.attention, "hasUnread": state.hasUnread, "display": display, "confidence": "\(state.confidence)",
            "badgeCount": state.badgeCount, "notifiedThroughTs": milliseconds(state.notifiedThroughTs),
            "reasons": state.reasons.map(\.rawValue).sorted(),
        ])
    }

    // MARK: App badge

    @Test("The committed app badges are what this calculator gives")
    func appBadges() throws {
        // swiftlint:disable:next force_try
        func room(_ name: String) -> RoomID { try! RoomID("!\(name):x.org") }
        func vector(_ name: String, evaluated: [String: Int?], unlisted: [String] = [], carried: [String: Int] = [:], excluded: [String] = [],
                    lowPriority: [String] = []) -> [String: Any] {
            let states = evaluated.map { key, count in
                RoomReadState(roomID: room(key), attention: count != nil, hasUnread: true, display: count == nil ? .none : .dot, confidence: .exact,
                              badgeCount: count ?? 0, reasons: [])
            }
            let carriedRooms = Dictionary(uniqueKeysWithValues: carried.map { (room($0.key), $0.value) })
            let counts = BadgeCalculator.attentionCounts(evaluated: states, unlistedRecords: unlisted.map(room), carried: carriedRooms,
                                                         excluded: Set(excluded.map(room)), lowPriority: Set(lowPriority.map(room)))
            let evaluatedJSON = Dictionary(uniqueKeysWithValues: states.map {
                ($0.roomID.rawValue, ["attention": $0.attention, "badgeCount": $0.badgeCount] as [String: Any])
            })
            return [
                "name": name, "evaluated": evaluatedJSON, "unlistedRecords": unlisted.map { room($0).rawValue },
                "carried": Dictionary(uniqueKeysWithValues: carriedRooms.map { ($0.key.rawValue, $0.value) }),
                "excluded": excluded.map { room($0).rawValue }, "lowPriority": lowPriority.map { room($0).rawValue },
                "expected": ["counts": Dictionary(uniqueKeysWithValues: counts.map { ($0.key.rawValue, $0.value) }),
                             "total": BadgeCalculator.total(counts), "carriedTotal": BadgeCalculator.total(carriedRooms)] as [String: Any],
            ]
        }
        try ConformanceFile.check("app_badge_v1.json", [
            vector("nothing", evaluated: [:]),
            vector("rooms add up", evaluated: ["a": 2, "b": 5, "c": nil]),
            vector("attention counts at least one", evaluated: ["a": 0]),
            vector("low-priority rooms add nothing", evaluated: ["a": 2, "b": 5], lowPriority: ["b"]),
            vector("excluded rooms add nothing", evaluated: ["a": 2, "b": 5], carried: ["b": 9], excluded: ["b"]),
            vector("pushes for rooms not listed yet", evaluated: ["a": 2], unlisted: ["a", "new", "new"]),
            vector("the larger of carried and counted", evaluated: ["a": 2, "b": 5], unlisted: ["new"], carried: ["a": 4, "b": 1, "new": 3]),
            vector("stored counts below zero count as zero", evaluated: ["a": 2], carried: ["a": -4, "b": -1, "c": 3]),
        ])
    }
}
