import Foundation
import HaloFoundation

/// `organize.list`: a shared checklist or todo list. Pure; the same events give
/// the same state on every client.
public enum ListModule {
    public static let kind = InteractiveKind.list
    public static let version = 1
    public static let maximumItems = 100
    public static let maximumTextLength = 200

    public enum Mode: String, Codable, Sendable { case checklist, todo }

    public struct RootItem: Codable, Sendable, Equatable {
        public let id: String
        public let text: String
        public let assignee: String?
        public let due: String?
        public init(id: String, text: String, assignee: String? = nil, due: String? = nil) {
            self.id = id; self.text = text; self.assignee = assignee; self.due = due
        }
    }

    public struct Root: Codable, Sendable, Equatable {
        public let title: String
        public let mode: Mode
        public let items: [RootItem]
        public init(title: String, mode: Mode, items: [RootItem]) { self.title = title; self.mode = mode; self.items = items }
    }

    public struct Item: Sendable, Equatable, Identifiable {
        public let id: String
        public internal(set) var text: String
        public let creator: UserID
        public internal(set) var isChecked = false
        public internal(set) var checkedBy: UserID?
        public internal(set) var assignee: UserID?
        /// `YYYY-MM-DD`.
        public internal(set) var due: String?
    }

    /// The latest operation that changed the list, for the line under the card.
    public struct Change: Sendable, Equatable {
        public let sender: UserID
        public let op: Op
        public let itemID: String?
        public let timestamp: Int64
    }

    public struct State: Sendable, Equatable {
        public let title: String
        public let mode: Mode
        public let creator: UserID
        /// Live items in creation order; removed ones are gone (tombstones).
        public internal(set) var items: [Item]
        public internal(set) var isClosed = false
        public internal(set) var lastChange: Change?
        /// IDs ever used, removed included: an `item.add` reusing one is ignored.
        var usedIDs: Set<String>

        public var checkedCount: Int { items.filter(\.isChecked).count }
        /// Nothing left to do: closed, or every item ticked. An empty open list still waits for its first item.
        public var isDone: Bool { isClosed || (!items.isEmpty && checkedCount == items.count) }
    }

    public enum Op: String, Sendable, CaseIterable {
        case add = "item.add", check = "item.check", edit = "item.edit", remove = "item.remove"
        case assign = "item.assign", due = "item.due", close = "list.close", reopen = "list.reopen"
    }

    // MARK: Reading

    public static func decodeRoot(_ envelope: InteractiveEnvelope) -> Root? {
        guard envelope.kind == kind, envelope.version == version,
              let root = InteractiveCodec.data(Root.self, from: envelope),
              isValidText(root.title), root.items.count <= maximumItems,
              Set(root.items.map(\.id)).count == root.items.count,
              root.items.allSatisfy(isValid)
        else { return nil }
        return root
    }

    /// The list after its operations. `operations` must come from `InteractiveReducer.operations`.
    public static func reduce(_ root: Root, creator: UserID, operations: [InteractiveEvent]) -> State {
        var state = State(
            title: root.title, mode: root.mode, creator: creator,
            items: root.items.map { item in
                Item(id: item.id, text: item.text, creator: creator, assignee: item.assignee.flatMap { try? UserID($0) }, due: item.due)
            },
            usedIDs: Set(root.items.map(\.id)))
        for event in operations { apply(event, to: &state) }
        return state
    }

    private struct ItemRef: Decodable { let item: String }
    private struct AddData: Decodable { let item: RootItem }
    private struct CheckData: Decodable { let item: String; let checked: Bool }
    private struct EditData: Decodable { let item: String; let text: String }
    private struct AssignData: Decodable { let item: String; let assignee: String? }
    private struct DueData: Decodable { let item: String; let due: String? }

    /// Applies one operation if it is valid and its sender may do it; otherwise leaves the state as it was.
    static func apply(_ event: InteractiveEvent, to state: inout State) {
        guard let name = event.envelope.op, let op = Op(rawValue: name) else { return }
        let sender = event.sender, isOwner = sender == state.creator
        func index(_ id: String) -> Int? { state.items.firstIndex { $0.id == id } }
        func decode<T: Decodable>(_ type: T.Type) -> T? { InteractiveCodec.data(type, from: event.envelope) }
        var itemID: String?

        switch op {
        case .close, .reopen:
            guard isOwner, state.isClosed == (op == .reopen) else { return }
            state.isClosed = op == .close
        default:
            // A closed list takes no item changes until it is reopened.
            guard !state.isClosed else { return }
            switch op {
            case .add:
                guard let data = decode(AddData.self), isValid(data.item), !state.usedIDs.contains(data.item.id),
                      state.items.count < maximumItems else { return }
                state.usedIDs.insert(data.item.id)
                state.items.append(Item(id: data.item.id, text: data.item.text, creator: sender,
                                        assignee: data.item.assignee.flatMap { try? UserID($0) }, due: data.item.due))
                itemID = data.item.id
            case .check:
                guard let data = decode(CheckData.self), let at = index(data.item) else { return }
                state.items[at].isChecked = data.checked
                state.items[at].checkedBy = data.checked ? sender : nil
                itemID = data.item
            case .edit:
                guard let data = decode(EditData.self), isValidText(data.text), let at = index(data.item),
                      isOwner || state.items[at].creator == sender else { return }
                state.items[at].text = data.text
                itemID = data.item
            case .remove:
                guard let data = decode(ItemRef.self), let at = index(data.item),
                      isOwner || state.items[at].creator == sender else { return }
                state.items.remove(at: at)
                itemID = data.item
            case .assign:
                guard let data = decode(AssignData.self), let at = index(data.item) else { return }
                let assignee: UserID?
                if let raw = data.assignee { guard let id = try? UserID(raw) else { return }; assignee = id } else { assignee = nil }
                // The list's creator assigns anyone; others may take an item or give back their own.
                let selfService = assignee == sender || (assignee == nil && state.items[at].assignee == sender)
                guard isOwner || selfService else { return }
                state.items[at].assignee = assignee
                itemID = data.item
            case .due:
                guard let data = decode(DueData.self), data.due.map(isValidDate) ?? true, let at = index(data.item),
                      isOwner || state.items[at].creator == sender else { return }
                state.items[at].due = data.due
                itemID = data.item
            case .close, .reopen:
                return
            }
        }
        state.lastChange = Change(sender: sender, op: op, itemID: itemID, timestamp: event.timestamp)
    }

    static func isValid(_ item: RootItem) -> Bool {
        isValidItemID(item.id) && isValidText(item.text)
            && (item.assignee.map { (try? UserID($0)) != nil } ?? true)
            && (item.due.map(isValidDate) ?? true)
    }

    public static func isValidText(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.count <= maximumTextLength
    }

    static func isValidItemID(_ id: String) -> Bool {
        (1...16).contains(id.count) && id.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) }
    }

    static func isValidDate(_ date: String) -> Bool {
        // Digits only: `Int` also takes a sign, and dropping empty parts would let `2027--01-01` through, which other clients refuse.
        let parts = date.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.map(\.utf8.count) == [4, 2, 2], parts.allSatisfy({ $0.utf8.allSatisfy { (0x30...0x39).contains($0) } }),
              let month = Int(parts[1]), let day = Int(parts[2]) else { return false }
        return (1...12).contains(month) && (1...31).contains(day)
    }

    // MARK: Writing

    /// A new item ID: 6 random base-32 characters.
    public static func newItemID<Generator: RandomNumberGenerator>(using generator: inout Generator) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz234567")
        return String((0..<6).map { _ in alphabet[Int.random(in: 0..<alphabet.count, using: &generator)] })
    }

    /// What other clients show for a new list (English).
    public static func fallback(_ root: Root) -> String {
        let head = root.mode == .checklist ? "☑️ Checklist: " : "📝 To-do: "  // l10n:exempt: message body sent to other clients
        return ([head + root.title] + root.items.map { "• \($0.text)" }).joined(separator: "\n")
    }

    public static func outgoingRoot(_ root: Root) throws(HaloError) -> OutgoingInteractive {
        guard isValidText(root.title), root.items.count <= maximumItems, root.items.allSatisfy(isValid) else {
            throw .invalidInput("LIST")
        }
        return OutgoingInteractive(role: .root, body: fallback(root), payload: try InteractiveCodec.encode(kind: kind, version: version, data: root))
    }

    /// A silent operation on the list at `root`. `opID` must be a fresh lowercase UUID.
    public static func outgoingOperation<Payload: Encodable>(_ op: Op, data: Payload, root: EventID, opID: String) throws(HaloError) -> OutgoingInteractive {
        OutgoingInteractive(role: .update, relatesTo: root,
                            payload: try InteractiveCodec.encode(kind: kind, version: version, op: op.rawValue, opID: opID, data: data))
    }

    /// Assigning someone else: a message that mentions them, so they are notified.
    public static func outgoingAssignment(item: Item, to assignee: UserID, assigneeName: String, root: EventID, opID: String) throws(HaloError) -> OutgoingInteractive {
        struct Assign: Encodable { let item: String; let assignee: String }
        let body = "📌 assigned “\(item.text)” to \(assigneeName)"  // l10n:exempt: message body sent to other clients
        return OutgoingInteractive(
            role: .notifyUpdate, body: body, mentions: [assignee], relatesTo: root,
            payload: try InteractiveCodec.encode(kind: kind, version: version, op: Op.assign.rawValue, opID: opID,
                                                 data: Assign(item: item.id, assignee: assignee.rawValue)))
    }
}
