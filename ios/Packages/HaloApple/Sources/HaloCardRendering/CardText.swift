import Foundation
import HaloDomain
import HaloFoundation

/// The words of cards that more than one view uses, in the reader's language (the English sentences sent to other clients are
/// `CardModule.fallback`). Presentation only.
public enum CardText {
    /// A status as a word: the chip on a card and its spoken label.
    public static func status(_ status: CardModule.Status) -> String {
        switch status {
        case .issued: String(localized: "Offered", bundle: .module)
        case .accepted: String(localized: "Available", bundle: .module)
        case .redeemed: String(localized: "Redeemed", bundle: .module)
        case .fulfilled: String(localized: "Fulfilled", bundle: .module)
        case .completed: String(localized: "Used", bundle: .module)
        case .expired: String(localized: "Expired", bundle: .module)
        case .rejected: String(localized: "Declined", bundle: .module)
        default: String(localized: "Withdrawn", bundle: .module)  // .cancelled; spelled out as the default for the error-copy lint
        }
    }

    /// What one step did, with who did it: "Alex accepted", "You redeemed".
    public static func step(_ op: CardModule.Op, actor: String) -> String {
        switch op {
        case .accept: String(localized: "\(actor) accepted", bundle: .module)
        case .reject: String(localized: "\(actor) declined", bundle: .module)
        case .cancel: String(localized: "\(actor) withdrew", bundle: .module)
        case .redeem: String(localized: "\(actor) redeemed", bundle: .module)
        case .fulfill: String(localized: "\(actor) fulfilled", bundle: .module)
        case .confirm: String(localized: "\(actor) confirmed", bundle: .module)
        case .dispute: String(localized: "\(actor) said not yet", bundle: .module)
        }
    }

    /// The SF Symbol of a step.
    public static func symbol(_ op: CardModule.Op) -> String {
        switch op {
        case .accept: "checkmark.circle.fill"
        case .reject: "xmark.circle.fill"
        case .cancel: "arrow.uturn.backward.circle.fill"
        case .redeem: "ticket.fill"
        case .fulfill: "hands.clap.fill"
        case .confirm: "checkmark.seal.fill"
        case .dispute: "hourglass.circle.fill"
        }
    }

    /// The name of the button that sends `op`.
    public static func action(_ op: CardModule.Op) -> String {
        switch op {
        case .accept: String(localized: "Accept", bundle: .module)
        case .reject: String(localized: "Decline", bundle: .module)
        case .cancel: String(localized: "Withdraw", bundle: .module)
        case .redeem: String(localized: "Redeem", bundle: .module)
        case .fulfill: String(localized: "Mark fulfilled", bundle: .module)
        case .confirm: String(localized: "Confirm", bundle: .module)
        case .dispute: String(localized: "Not yet", bundle: .module)
        }
    }

    /// "Waiting for Alex".
    public static func waiting(for name: String) -> String { String(localized: "Waiting for \(name)", bundle: .module) }

    /// Who a person in a card is called: "You" for the signed-in person, else the shown name, else the part of the ID before the
    /// colon, never a full Matrix ID.
    public static func name(of user: UserID, me: UserID?, shown: String?) -> String {
        if user == me { return String(localized: "You", bundle: .module) }
        if let shown, !shown.isEmpty { return shown }
        let local = user.rawValue.drop(while: { $0 == "@" }).prefix(while: { $0 != ":" })
        return local.isEmpty ? String(localized: "Someone", bundle: .module) : String(local)
    }
}
