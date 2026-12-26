import HaloFoundation

/// The card and list index with each event's origin as it stands now (`EventOrigin.judged`). Asked at each read instead of being
/// stored: an accepted identity change counts at once.
public struct ProvenCardIndex: CardIndexPort, ListIndexPort {
    private let index: any CardIndexPort & ListIndexPort
    private let identities: any IdentityChangePort
    private let isEncrypted: @Sendable (RoomID) async -> Bool

    /// - Parameter isEncrypted: whether a room is encrypted now; true when it can't be told.
    public init(_ index: any CardIndexPort & ListIndexPort, identities: any IdentityChangePort, isEncrypted: @escaping @Sendable (RoomID) async -> Bool) {
        self.index = index
        self.identities = identities
        self.isEncrypted = isEncrypted
    }

    public func cards(involving user: UserID, in room: RoomID?, after cursor: CardIndexCursor?, limit: Int) async throws(HaloError) -> [IndexedCardEvents] {
        try await judged(try await index.cards(involving: user, in: room, after: cursor, limit: limit))
    }

    public func card(room: RoomID, root: EventID) async throws(HaloError) -> IndexedCardEvents? {
        try await judged([try await index.card(room: room, root: root)].compactMap { $0 }).first
    }

    public func listsAndLedgers(in room: RoomID?, limit: Int) async throws(HaloError) -> [IndexedCardEvents] {
        try await judged(try await index.listsAndLedgers(in: room, limit: limit))
    }

    private func judged(_ found: [IndexedCardEvents]) async throws(HaloError) -> [IndexedCardEvents] {
        var encrypted: Set<RoomID> = []
        for room in Set(found.map(\.room)) where await isEncrypted(room) { encrypted.insert(room) }
        guard !encrypted.isEmpty else { return found }
        let changed = try await identities.unaccepted(in: encrypted)
        return found.map { item in
            func judge(_ event: InteractiveEvent) -> InteractiveEvent {
                event.with(origin: event.origin.judged(senderChanged: changed.contains(event.sender), roomIsEncrypted: encrypted.contains(item.room)))
            }
            return IndexedCardEvents(room: item.room, root: judge(item.root), operations: item.operations.map(judge))
        }
    }
}
