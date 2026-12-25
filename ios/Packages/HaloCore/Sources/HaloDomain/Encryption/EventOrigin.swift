import HaloFoundation

/// What is known about who sent an event. The homeserver names a sender for every event; only encryption shows that the name is true.
/// Badges, cards, lists, ledgers, wheels and LifeShare count an event only when `counts` (ADR-0028, 0029, 0030, 0033).
public enum EventOrigin: String, Sendable, Hashable, Codable {
    /// Encrypted by a device that the sender's identity signed.
    case proven
    /// Sent while the room wasn't encrypted: the homeserver's word is all there is, for this event as for the whole room.
    case clear
    /// An unknown or unsigned device, a key from a backup or somebody else, or cleartext in an encrypted room.
    case unproven

    public var counts: Bool { self != .unproven }

    /// The origin as it stands now. Asked at each read instead of being stored: an accepted identity change counts at once, and
    /// cleartext stops counting once its room is encrypted, because the homeserver also chooses its time.
    public func judged(senderChanged: Bool, roomIsEncrypted: Bool) -> EventOrigin {
        switch self {
        case .proven: senderChanged ? .unproven : .proven
        case .clear: roomIsEncrypted ? .unproven : .clear
        case .unproven: .unproven
        }
    }
}
