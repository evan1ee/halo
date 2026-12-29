import Foundation
import HaloFoundation

/// The contents of a sign-in QR code: bytes, not text. `description` never contains them.
public struct QRSignInCode: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    public let bytes: Data
    public init(bytes: Data) { self.bytes = bytes }

    /// Whether this can be a Matrix sign-in code (MSC4108's prefix), so a scanner can pass over every other QR code.
    public var isSignInCode: Bool { bytes.starts(with: Data("MATRIX".utf8)) }

    public var description: String { "QRSignInCode(<redacted>)" }
    public var debugDescription: String { description }
}

/// Which of the two devices shows the code. Either can; the other one scans it.
public enum QRSignInMethod: Sendable, Equatable {
    case scan(QRSignInCode)
    case show
}

/// Where an attempt is, on the new device and on the signed-in one that approves it.
public enum QRSignInStep: Sendable, Equatable {
    case starting
    case showingCode(QRSignInCode)
    /// This device showed the code: the person types the two digits the other one shows.
    case enteringDigits
    case checkingDigits
    /// This device scanned: it shows the two digits to type on the other one.
    case showingDigits(String)
    /// Signed-in device: the server's page where the person approves the new device. `opened` once they went there.
    case approving(page: URL, opened: Bool)
    /// New device: the code the person types on the approval page, or compares when the page already shows it.
    case waitingForApproval(userCode: String)
    case syncingKeys
    /// Signed-in device only: the new device is signed in and verified.
    case done
    case failed(HaloError)

    /// Whether nothing more happens in this attempt.
    public var isFinal: Bool {
        switch self {
        case .done, .failed: true
        default: false
        }
    }
}

/// The two digits that prove both devices talk to each other and not to somebody in between.
public enum QRCheckDigits {
    public static let count = 2

    /// The value of exactly two ASCII digits, otherwise `nil`.
    public static func value(_ text: String) -> UInt8? {
        let digits = text.utf8
        guard digits.count == count, digits.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return UInt8(text)
    }
}

/// Which page may be opened to approve a new device. Its address is sent by the *new* device, so whoever holds that one could
/// send the person to a page that imitates their server's: only a page on an origin the account's own server names is opened.
public enum QRApprovalPage {
    public static func url(_ text: String, serverPages: [String], allowsLocalHTTP: Bool = false) -> URL? {
        guard let page = AccountPageAddress.url(text, allowsLocalHTTP: allowsLocalHTTP), let origin = origin(page) else { return nil }
        let allowed = serverPages.compactMap { AccountPageAddress.url($0, allowsLocalHTTP: allowsLocalHTTP).flatMap(Self.origin) }
        return allowed.contains(origin) ? page : nil
    }

    private static func origin(_ url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), let host = url.host()?.lowercased() else { return nil }
        return "\(scheme)://\(host):\(url.port ?? (scheme == "https" ? 443 : 80))"
    }
}
