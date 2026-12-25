import HaloDomain
import MatrixRustSDK

/// What the SDK knows about the device an event was encrypted on. Shared by everything that counts events by sender: Coin, badges,
/// cards, lists, wheels and LifeShare.
enum SenderOrigin: Equatable {
    /// Signed by the sender's identity. Whether that identity changed is asked at each read (`IdentityChangePort`).
    case proven
    /// Unsigned or unknown, or its key came from a backup or another person, who could have made it up.
    case unproven
    /// The homeserver's word only: the key is known to belong to someone other than the sender, or the event was sent in the clear
    /// in an encrypted room.
    case notTheirs

    /// From the lax shield: the strict one gives the same answer for an unsigned device as for a person nobody has verified yet.
    init(shield: ShieldState) {
        self = switch shield {
        case .none: .proven
        case .red(.mismatchedSender), .grey(.mismatchedSender), .red(.sentInClear), .grey(.sentInClear): .notTheirs
        case .red, .grey: .unproven
        }
    }
}

extension EventOrigin {
    /// Of a timeline item. The SDK gives none a shield in a room that isn't encrypted, nor a message this device is still sending.
    init(of item: EventTimelineItem, inEncryptedRoom isEncrypted: Bool = true) {
        self.init(shield: item.lazyProvider.getShields(strict: false), inEncryptedRoom: isEncrypted)
    }

    init(shield: ShieldState, inEncryptedRoom isEncrypted: Bool = true) {
        self = switch SenderOrigin(shield: shield) {
        case .proven: isEncrypted ? .proven : .clear
        case .unproven, .notTheirs: .unproven
        }
    }

    /// Of an event a room listener delivered: without encryption info it came in the clear.
    init(live encryption: EventEncryptionInfo?, inEncryptedRoom isEncrypted: Bool) {
        guard let encryption else {
            self = isEncrypted ? .unproven : .clear
            return
        }
        self.init(shield: encryption.shieldState)
    }
}

extension Room {
    /// Whether what comes without encryption has to be doubted: also while the SDK doesn't know the room's state.
    var countsAsEncrypted: Bool { encryptionState() != .notEncrypted }
}
