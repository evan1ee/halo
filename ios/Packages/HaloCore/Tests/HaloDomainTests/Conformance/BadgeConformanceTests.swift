import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// Owns docs/conformance/badge_v1.json (web: web/src/domain/__tests__/badgeConformance.test.ts).
@Suite("Badge conformance vectors (shared with Halo Web)")
struct BadgeConformanceTests {
    typealias F = HaloBadgeFixture
    typealias Object = [String: CanonicalJSON.Value]

    @Test("The committed badge rooms are what this reducer gives")
    func vectors() throws {
        try ConformanceFile.check("badge_v1.json", (Self.lifecycle() + Self.trust() + Self.origin() + Self.order() + Self.malformed()).map(Self.json))
    }

    // MARK: Cases

    static func room(_ name: String, _ build: (inout F) -> Void) -> (String, F) {
        var fixture = F()
        build(&fixture)
        return (name, fixture)
    }

    static func lifecycle() -> [(String, F)] {
        [
            room("award to two, one accepts and one declines") { f in
                let award = f.award(definition: f.define(), to: [F.bob, F.carol])
                f.respond(.accept, to: award, as: F.bob, id: "r_bob")
                f.respond(.decline, to: award, as: F.carol, id: "r_carol")
            },
            room("an old award keeps its revision") { f in
                let first = f.define()
                f.award(definition: first, to: [F.bob])
                f.define(revision: 2, name: "Midnight Owl", as: F.dan)
            },
            room("an archived badge cannot be awarded") { f in
                let first = f.define()
                f.award(definition: first, to: [F.bob])
                f.define(revision: 2, status: .archived)
                f.award("award_two", definition: first, to: [F.carol])
            },
            room("revoked after it was accepted") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                f.respond(.accept, to: award, as: F.bob, id: "r_bob")
                f.revoke(award, recipient: F.bob, as: F.dan, id: "rev_bob")
            },
            room("revoked while pending, then answered") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                f.revoke(award, recipient: F.bob, reason: nil, id: "rev_bob")
                f.respond(.accept, to: award, as: F.bob, id: "r_late")
            },
            room("a declined award is not revoked") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                f.respond(.decline, to: award, as: F.bob, id: "r_bob")
                f.revoke(award, recipient: F.bob, id: "rev_bob")
            },
            room("a second award of a badge someone holds is a duplicate") { f in
                let definition = f.define()
                f.award(definition: definition, to: [F.bob])
                let second = f.award("award_two", definition: definition, to: [F.bob, F.carol])
                f.respond(.accept, to: second, as: F.bob, id: "r_second")
            },
            room("a duplicate stays one after the first is revoked") { f in
                let definition = f.define()
                let first = f.award(definition: definition, to: [F.bob])
                f.respond(.accept, to: first, as: F.bob, id: "r_first")
                f.award("award_two", definition: definition, to: [F.bob])
                f.revoke(first, recipient: F.bob, id: "rev_first")
                f.award("award_three", definition: definition, to: [F.bob])
            },
            room("awarded while pending, declined later") { f in
                let definition = f.define()
                let first = f.award(definition: definition, to: [F.bob])
                f.award("award_two", definition: definition, to: [F.bob])
                f.respond(.decline, to: first, as: F.bob, id: "r_first")
            },
            room("awarded again after declining") { f in
                let definition = f.define()
                let first = f.award(definition: definition, to: [F.bob])
                f.respond(.decline, to: first, as: F.bob, id: "r_first")
                f.award("award_two", definition: definition, to: [F.bob])
            },
        ]
    }

    static func trust() -> [(String, F)] {
        [
            room("events without an anchor count for nothing") { f in
                f.define("badge_eve", as: F.eve, anchored: false)
                let definition = f.define()
                f.award("award_eve", definition: definition, to: [F.eve], as: F.eve, anchored: false)
                let award = f.award(definition: definition, to: [F.bob])
                f.revoke(award, recipient: F.bob, as: F.eve, id: "rev_eve", anchored: false)
            },
            room("an anchor from another sender") { f in
                let award = HaloBadgeAward(awardID: "award_eve", badgeID: "badge_night", definition: f.define(), recipients: [F.eve], message: nil)
                // swiftlint:disable:next force_try
                f.send(try! HaloBadgeWire.award(award, salt: "salt_eve_award"), as: F.eve, id: "ev_eve", anchorKey: .award(awardID: "award_eve"),
                       anchorSender: F.alice)
            },
            room("only the recipient answers") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                f.respond(.accept, to: award, as: F.eve, id: "r_eve")
                f.respond(.decline, to: award, as: F.alice, id: "r_alice")
            },
            room("events and anchors of another room") { f in
                var elsewhere = F(room: F.otherRoom)
                let foreign = elsewhere.define("badge_foreign")
                f.events += elsewhere.events
                f.anchors += elsewhere.anchors
                f.award(badge: "badge_foreign", definition: foreign, to: [F.bob])
            },
            room("an award that names another badge's revision") { f in
                f.define()
                f.award(definition: f.define("badge_other"), to: [F.bob])
            },
            room("an award from before the revision it names") { f in
                f.award(definition: f.define(), to: [F.bob], at: 1_500)
            },
            room("changed content") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                change(&f, award) { $0["recipients"] = .array([.string(F.eve.rawValue)]) }
            },
            room("locked, deleted and missing events are reported") { f in
                let definition = f.define()
                let locked = f.award(definition: definition, to: [F.bob])
                let removed = f.award("award_two", definition: definition, to: [F.carol])
                let missing = f.award("award_three", definition: definition, to: [F.eve])
                f.events = f.events.compactMap { event in
                    switch event.eventID {
                    case locked: replacing(event, type: nil, .undecryptable)
                    case removed: replacing(event, type: event.type, .redacted)
                    case missing: nil
                    default: event
                    }
                }
            },
        ]
    }

    static func origin() -> [(String, F)] {
        [
            room("a definition nobody can tell the sender of") { f in
                let definition = f.define()
                f.award(definition: definition, to: [F.bob])
                doubt(&f, definition)
            },
            room("an award nobody can tell the sender of") { f in
                let definition = f.define()
                doubt(&f, f.award(definition: definition, to: [F.bob]))
                f.award("award_two", definition: definition, to: [F.bob])
            },
            room("a revocation nobody can tell the sender of") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                f.respond(.accept, to: award, as: F.bob, id: "r_bob")
                doubt(&f, f.revoke(award, recipient: F.bob, id: "rev_bob"))
            },
            room("an answer nobody can tell the sender of leaves the award pending") { f in
                doubt(&f, f.respond(.accept, to: f.award(definition: f.define(), to: [F.bob]), as: F.bob, id: "r_bob"))
            },
            room("a doubtful first answer doesn't stand in the way of the real one") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                doubt(&f, f.respond(.decline, to: award, as: F.bob, id: "r_doubtful"))
                f.respond(.accept, to: award, as: F.bob, id: "r_bob")
            },
            room("events of a room that isn't encrypted count") { f in
                f.respond(.accept, to: f.award(definition: f.define(), to: [F.bob]), as: F.bob, id: "r_bob")
                f.events = f.events.map { $0.with(origin: .clear) }
            },
        ]
    }

    static func order() -> [(String, F)] {
        [
            room("the first answer wins, whatever arrives later") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                let answered = f.tick()
                f.respond(.accept, to: award, as: F.bob, id: "r_phone", at: answered)
                f.respond(.decline, to: award, as: F.bob, id: "r_later", at: answered + 10)
                f.events.reverse()
                f.anchors.reverse()
            },
            room("answers at the same moment go by event ID") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                let answered = f.tick()
                f.respond(.accept, to: award, as: F.bob, id: "r_b", at: answered)
                f.respond(.decline, to: award, as: F.bob, id: "r_a", at: answered)
            },
            room("an answer from before the award") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                f.respond(.accept, to: award, as: F.bob, id: "r_early", at: 10)
            },
            room("the same event twice") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                f.respond(.accept, to: award, as: F.bob, id: "r_bob")
                f.events += f.events
            },
            room("the first copy of an event ID counts") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                f.events += f.events
                let last = f.events.count - 1
                f.events[last] = replacing(f.events[last], type: f.events[last].type, .redacted)
                f.respond(.accept, to: award, as: F.bob, id: "r_bob")
            },
        ]
    }

    static func malformed() -> [(String, F)] {
        let definitions: [(String, (inout Object) -> Void)] = [
            ("an unknown status", { $0["status"] = .string("paused") }),
            ("no status", { $0["status"] = nil }),
            ("an unknown shape and material", { $0["artwork"] = template(shape: "star", material: "unobtainium", symbol: "star") }),
            ("no artwork", { $0["artwork"] = nil }),
            ("a symbol Halo doesn't write", { $0["artwork"] = template(shape: "medal", material: "gold", symbol: "Bad Symbol") }),
            ("a picture in a frame", { $0["artwork"] = image(url: "mxc://x.org/a", width: 64) }),
            ("a picture from the web", { $0["artwork"] = image(url: "https://x.org/a.png", width: 64) }),
            ("a picture without a size", { $0["artwork"] = image(url: "mxc://x.org/a", width: 0) }),
            ("spaces around the name", { $0["name"] = .string(" Night Owl ") }),
            ("an empty name", { $0["name"] = .string("") }),
            ("a name of 48 emoji", { $0["name"] = .string(String(repeating: "👍🏽", count: 48)) }),
            ("a name of 49 emoji", { $0["name"] = .string(String(repeating: "👍🏽", count: 49)) }),
            ("no description", { $0["description"] = nil }),
            ("a description of 501 characters", { $0["description"] = .string(String(repeating: "a", count: 501)) }),
            ("no salt", { $0["salt"] = nil }),
            ("a newer version", { $0["v"] = .integer(2) }),
            ("another revision than its anchor", { $0["rev"] = .integer(2) }),
            ("another badge than its anchor", { $0["badge_id"] = .string("badge_other") }),
        ]
        let awards: [(String, (inout Object) -> Void)] = [
            ("one recipient who is no user", { $0["recipients"] = .array([.string(F.bob.rawValue), .string("carol")]) }),
            ("a recipient with a space", { $0["recipients"] = .array([.string("@bo b:x.org")]) }),
            ("the same recipient twice", { $0["recipients"] = .array([.string(F.bob.rawValue), .string(F.bob.rawValue)]) }),
            ("no recipients", { $0["recipients"] = .array([]) }),
            ("a message that is no text", { $0["message"] = .integer(5) }),
            ("a message of 1001 characters", { $0["message"] = .string(String(repeating: "a", count: 1_001)) }),
            ("a definition that is no event", { $0["definition"] = .string("def") }),
            ("no salt", { $0["salt"] = nil }),
            ("another ID than its anchor", { $0["award_id"] = .string("award_two") }),
        ]
        let revokes: [(String, (inout Object) -> Void)] = [
            ("no award", { $0["award"] = nil }),
            ("another award event", { $0["award"] = .string("$other") }),
            ("another recipient than its anchor", { $0["recipient"] = .string(F.carol.rawValue) }),
            ("a reason of 501 characters", { $0["reason"] = .string(String(repeating: "a", count: 501)) }),
            ("no salt", { $0["salt"] = nil }),
        ]
        let responses: [(String, (inout Object) -> Void)] = [
            ("no op_id", { $0["op_id"] = nil }),
            ("a short op_id", { $0["op_id"] = .string("short") }),
            ("another answer", { $0["answer"] = .string("maybe") }),
            ("a newer version", { $0["v"] = .integer(2) }),
        ]
        return definitions.map { name, edit in
            room("definition with \(name)") { f in
                let definition = f.define()
                resend(&f, definition, edit)
                f.award(definition: definition, to: [F.bob])
            }
        } + awards.map { name, edit in
            room("award with \(name)") { f in resend(&f, f.award(definition: f.define(), to: [F.bob]), edit) }
        } + revokes.map { name, edit in
            room("revocation with \(name)") { f in
                resend(&f, f.revoke(f.award(definition: f.define(), to: [F.bob]), recipient: F.bob, id: "rev_bob"), edit)
            }
        } + responses.map { name, edit in
            room("answer with \(name)") { f in
                change(&f, f.respond(.accept, to: f.award(definition: f.define(), to: [F.bob]), as: F.bob, id: "r_bob"), edit)
            }
        } + [
            room("an answer related to another award") { f in
                let award = f.award(definition: f.define(), to: [F.bob])
                let answer = f.respond(.accept, to: award, as: F.bob, id: "r_bob")
                let index = f.events.count - 1, event = f.events[index]
                change(&f, answer) { $0["m.relates_to"] = .object(["rel_type": .string("m.reference"), "event_id": .string("$other")]) }
                f.events[index] = HaloBadgeEvent(eventID: event.eventID, room: event.room, sender: event.sender, timestamp: event.timestamp,
                                                 type: event.type, relatesTo: F.id("other"), payload: f.events[index].payload)
            },
            room("anchors Halo doesn't write are skipped") { f in
                let definition = f.define()
                let content = f.anchors[0].contentJSON
                for key in ["", "def:badge_night:01", "def:badge_night:0", "def:x:1", "award:", "award:award_one:x", "revoke:award_one:bob", "other:award_one"] {
                    f.anchors.append(HaloBadgeAnchor(room: f.room, stateKey: key, sender: F.alice, contentJSON: content))
                }
                let hash = String(repeating: "A", count: 64)
                for (key, content) in [("award:award_blank", "{}"), ("award:award_newer", "{\"event_id\":\"\(definition.rawValue)\",\"hash\":\"\(hash.lowercased())\",\"v\":2}"),
                                       ("award:award_upper", "{\"event_id\":\"\(definition.rawValue)\",\"hash\":\"\(hash)\",\"v\":1}")] {
                    f.anchors.append(HaloBadgeAnchor(room: f.room, stateKey: key, sender: F.alice, contentJSON: Data(content.utf8)))
                }
            },
            room("an anchor of another kind of event") { f in
                f.define()
                f.anchors.append(HaloBadgeAnchor(room: f.room, stateKey: "award:award_one", sender: F.alice, contentJSON: f.anchors[0].contentJSON))
            },
        ]
    }

    static func template(shape: String, material: String, symbol: String) -> CanonicalJSON.Value {
        .object(["template": .object(["shape": .string(shape), "material": .string(material), "symbol": .string(symbol)])])
    }

    static func image(url: String, width: Int64) -> CanonicalJSON.Value {
        .object(["image": .object(["url": .string(url), "w": .integer(width), "h": .integer(64),
                                   "frame": .object(["shape": .string("shield"), "material": .string("silver"), "symbol": .string("star")])])])
    }

    static func replacing(_ event: HaloBadgeEvent, type: String?, _ payload: HaloBadgeEvent.Payload) -> HaloBadgeEvent {
        HaloBadgeEvent(eventID: event.eventID, room: event.room, sender: event.sender, timestamp: event.timestamp, type: type,
                       relatesTo: event.relatesTo, payload: payload)
    }

    static func doubt(_ fixture: inout F, _ eventID: EventID) {
        fixture.events = fixture.events.map { $0.eventID == eventID ? $0.with(origin: .unproven) : $0 }
    }

    /// Changes an event's content and leaves its anchor as it was.
    static func change(_ fixture: inout F, _ eventID: EventID, _ edit: (inout Object) -> Void) {
        guard let index = fixture.events.firstIndex(where: { $0.eventID == eventID }), case .content(let value) = fixture.events[index].payload,
              var object = value.object else { return }
        edit(&object)
        fixture.events[index] = replacing(fixture.events[index], type: fixture.events[index].type, .content(.object(object)))
    }

    /// Changes an event's content as its own sender would: the anchor carries the hash of what was sent.
    static func resend(_ fixture: inout F, _ eventID: EventID, _ edit: (inout Object) -> Void) {
        change(&fixture, eventID, edit)
        guard let event = fixture.events.first(where: { $0.eventID == eventID }), case .content(let value) = event.payload,
              let object = value.object, let type = event.type,
              let index = fixture.anchors.firstIndex(where: { $0.target?.eventID == eventID }) else { return }
        let anchor = fixture.anchors[index]
        let hash = HaloBadgeWire.hash(type: type, content: object, sender: event.sender, room: event.room)
        fixture.anchors[index] = HaloBadgeAnchor(room: anchor.room, stateKey: anchor.stateKey, sender: anchor.sender,
                                                 contentJSON: HaloBadgeWire.anchorContentJSON(event: eventID, hash: hash))
    }

    // MARK: JSON

    static func parsed(_ data: Data) -> Any { (try? JSONSerialization.jsonObject(with: data)) ?? [String: Any]() }

    static func json(_ name: String, _ fixture: F) -> [String: Any] {
        let events = fixture.events.map { event in
            let (state, content): (String, Any?) = switch event.payload {
            case .content(let value): ("content", parsed(CanonicalJSON.encode(value)))
            case .redacted: ("redacted", nil)
            case .undecryptable: ("undecryptable", nil)
            }
            return ConformanceFile.object(["eventID": event.eventID.rawValue, "room": event.room.rawValue, "sender": event.sender.rawValue,
                                           "timestamp": event.timestamp, "type": event.type, "state": state, "content": content,
                                           "origin": event.origin == .proven ? nil : event.origin.rawValue])
        }
        let anchors: [[String: Any]] = fixture.anchors.map {
            ["room": $0.room.rawValue, "stateKey": $0.stateKey, "sender": $0.sender.rawValue, "content": parsed($0.contentJSON)]
        }
        let state = fixture.state
        let badges = state.badges.mapValues { badge -> [String: Any] in
            let current = badge.current.definition, frame = current.artwork.frame
            return ["eventID": badge.current.eventID.rawValue, "revision": current.revision, "status": current.status.rawValue, "name": current.name,
                    "description": current.description, "shape": frame.shape.rawValue, "material": frame.material.rawValue, "symbol": frame.symbol]
        }
        let grants = state.grants.map { grant in
            ConformanceFile.object([
                "award": grant.awardEventID.rawValue, "awardID": grant.awardID, "badgeID": grant.badgeID, "definition": grant.definition.eventID.rawValue,
                "issuer": grant.issuer.rawValue, "issuedAt": grant.issuedAt, "recipient": grant.recipient.rawValue, "message": grant.message,
                "status": grant.status.rawValue, "revokeReason": grant.revocation?.reason, "revokedAfterAccept": grant.revocation?.wasAccepted,
            ])
        }
        let expected: [String: Any] = ["badges": badges, "grants": grants, "problems": state.problems.map { "\($0.stateKey) \($0.kind.rawValue)" }]
        return ["name": name, "room": fixture.room.rawValue, "events": events, "anchors": anchors, "expected": expected]
    }
}
