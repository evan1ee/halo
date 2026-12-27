import Foundation
import HaloFoundation

/// A User-Interactive Authentication (UIAA) stage required by a homeserver during account registration.
public enum RegistrationStage: Sendable, Hashable {
    case dummy
    case registrationToken
    case terms
    case emailIdentity
    case unsupported(String)

    public init(stageType: String) {
        switch stageType {
        case "m.login.dummy": self = .dummy
        case "m.login.registration_token": self = .registrationToken
        case "m.login.terms": self = .terms
        case "m.login.email.identity": self = .emailIdentity
        default: self = .unsupported(stageType)
        }
    }

    public var stageType: String {
        switch self {
        case .dummy: "m.login.dummy"
        case .registrationToken: "m.login.registration_token"
        case .terms: "m.login.terms"
        case .emailIdentity: "m.login.email.identity"
        case .unsupported(let raw): raw
        }
    }
}

/// A policy document presented during the `m.login.terms` registration stage.
public struct RegistrationTermDocument: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let version: String
    public let url: URL

    public init(id: String, name: String, version: String, url: URL) {
        self.id = id
        self.name = name
        self.version = version
        self.url = url
    }
}

/// One ordered list of UIAA stages that satisfies registration on a homeserver.
public struct RegistrationFlow: Sendable, Equatable {
    public let stages: [RegistrationStage]

    public init(stages: [RegistrationStage]) {
        self.stages = stages
    }

    /// Whether Halo supports every stage in this flow without bypassing any server checks.
    public var isSupported: Bool {
        stages.allSatisfy {
            if case .unsupported = $0 { return false }
            return true
        }
    }
}

/// The current server-issued UIAA challenge state during account registration.
public struct RegistrationChallenge: Sendable, Equatable {
    public let session: String
    public let flows: [RegistrationFlow]
    public let completed: [RegistrationStage]
    public let terms: [RegistrationTermDocument]

    public init(
        session: String,
        flows: [RegistrationFlow],
        completed: [RegistrationStage] = [],
        terms: [RegistrationTermDocument] = []
    ) {
        self.session = session
        self.flows = flows
        self.completed = completed
        self.terms = terms
    }
}

/// What a homeserver supports for creating new accounts.
public enum RegistrationProbe: Sendable, Equatable {
    case passwordUIAA(RegistrationChallenge)
    case oidcCreateAccount
    case externalBrowser(URL)
    case requiresUnsupportedStage(stages: [String], fallbackURL: URL?)
    case disabled
}

/// Authentication payload for one registration UIAA stage. `description` never exposes tokens or secrets.
public enum RegistrationStageAuth: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    case dummy
    case registrationToken(String)
    case terms
    case emailIdentity(sid: String, clientSecret: String)

    public var description: String {
        switch self {
        case .dummy: "RegistrationStageAuth.dummy"
        case .registrationToken: "RegistrationStageAuth.registrationToken(<redacted>)"
        case .terms: "RegistrationStageAuth.terms"
        case .emailIdentity: "RegistrationStageAuth.emailIdentity(<redacted>)"
        }
    }

    public var debugDescription: String { description }
}

/// One step submitted to `POST /_matrix/client/v3/register`. `description` never exposes credentials or tokens.
public struct RegistrationRequest: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    public let username: String
    public let password: String
    public let deviceDisplayName: String
    public let session: String
    public let stageAuth: RegistrationStageAuth

    public init(
        username: String,
        password: String,
        deviceDisplayName: String,
        session: String,
        stageAuth: RegistrationStageAuth
    ) {
        self.username = username
        self.password = password
        self.deviceDisplayName = deviceDisplayName
        self.session = session
        self.stageAuth = stageAuth
    }

    public var description: String { "RegistrationRequest(<redacted>)" }
    public var debugDescription: String { description }
}

/// Server answer after submitting a registration UIAA stage.
public enum RegistrationStepResult: Sendable, Equatable {
    case needsStage(RegistrationChallenge)
    case completed(StoredSession)
}

/// Tracking handle returned when requesting an email verification token during registration.
public struct EmailValidationToken: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    public let sid: String
    public let clientSecret: String
    public let sendAttempt: Int

    public init(sid: String, clientSecret: String, sendAttempt: Int) {
        self.sid = sid
        self.clientSecret = clientSecret
        self.sendAttempt = sendAttempt
    }

    public var description: String { "EmailValidationToken(<redacted>)" }
    public var debugDescription: String { description }
}

/// Pure rules for selecting registration flows and validating Matrix account inputs.
public enum RegistrationFlowPolicy {
    public static let minimumPasswordLength = 8

    /// Picks the shortest fully-supported flow that includes every `completed` stage.
    /// Ties prefer flows that do not require email verification.
    public static func selectFlow(
        from flows: [RegistrationFlow],
        completed: [RegistrationStage]
    ) -> RegistrationFlow? {
        let completedSet = Set(completed)
        let eligible = flows.filter { flow in
            flow.isSupported && completedSet.isSubset(of: Set(flow.stages))
        }
        return eligible.min { lhs, rhs in
            if lhs.stages.count != rhs.stages.count {
                return lhs.stages.count < rhs.stages.count
            }
            let lhsHasEmail = lhs.stages.contains(.emailIdentity)
            let rhsHasEmail = rhs.stages.contains(.emailIdentity)
            if lhsHasEmail != rhsHasEmail {
                return !lhsHasEmail
            }
            return false
        }
    }

    /// Returns the first stage in `flow` that is not yet present in `completed`.
    public static func nextStage(in flow: RegistrationFlow, completed: [RegistrationStage]) -> RegistrationStage? {
        let completedSet = Set(completed)
        return flow.stages.first { !completedSet.contains($0) }
    }

    /// Returns sorted, unique raw stage names for all unsupported stages across `flows`.
    public static func unsupportedStageNames(from flows: [RegistrationFlow]) -> [String] {
        var names = Set<String>()
        for flow in flows {
            for stage in flow.stages {
                if case .unsupported(let raw) = stage {
                    names.insert(raw)
                }
            }
        }
        return names.sorted()
    }

    /// Validates a Matrix user ID localpart using the historical safe grammar (`a-z`, `0-9`, `.`, `_`, `=`, `-`, `/`, `+`),
    /// non-empty and at most 255 UTF-8 bytes.
    public static func isValidUsername(_ username: String) -> Bool {
        let utf8 = username.utf8
        guard !utf8.isEmpty, utf8.count <= 255 else { return false }
        return utf8.allSatisfy { byte in
            (byte >= 0x61 && byte <= 0x7A)      // a-z
                || (byte >= 0x30 && byte <= 0x39) // 0-9
                || byte == 0x2E                   // .
                || byte == 0x5F                   // _
                || byte == 0x3D                   // =
                || byte == 0x2D                   // -
                || byte == 0x2F                   // /
                || byte == 0x2B                   // +
        }
    }
}
