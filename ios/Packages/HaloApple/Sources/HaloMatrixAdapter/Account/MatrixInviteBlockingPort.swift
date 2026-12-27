import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `InviteBlockingPort` over the account data `m.invite_permission_config` (MSC4380, Matrix 1.18).
///
/// The SDK's `getInvitePermission` answers from its store, where "never set" and "not synced yet" both read as allowed, and
/// `setInvitePermission` neither checks that the server enforces the setting nor keeps other keys of the content. So the
/// server's own copy is read and written, and the SDK only tells when it changed.
public final class MatrixInviteBlockingPort: InviteBlockingPort {
    private let session: MatrixSessionPort

    public init(session: MatrixSessionPort) { self.session = session }

    public func state() async throws(HaloError) -> InviteBlocking {
        try await InviteBlockingAccount(try await session.signedInClient()).state()
    }

    public func setBlocked(_ blocked: Bool) async throws(HaloError) -> InviteBlocking {
        try await InviteBlockingAccount(try await session.signedInClient()).setBlocked(blocked)
    }

    public func changes() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let task = Task { [session] in
            let (raw, received) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
            do {
                // The SDK reports its stored value as soon as it listens: that is the first yield.
                let handle = try await session.signedInClient().subscribeToInvitePermission(listener: Listener(received))
                for await _ in raw { continuation.yield() }
                handle.cancel()
            } catch {
                continuation.yield()  // Nothing to follow, but the setting can still be read once.
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    private final class Listener: InvitePermissionListener {
        private let received: AsyncStream<Void>.Continuation
        init(_ received: AsyncStream<Void>.Continuation) { self.received = received }
        func onChange(invitePermission: InvitePermissionState) { received.yield() }
    }
}

/// The setting on one account's server.
struct InviteBlockingAccount: Sendable {
    static let type = "m.invite_permission_config"

    /// The body of `GET /_matrix/client/versions`.
    let versions: @Sendable () async throws -> Data
    let accountData: ServerAccountData

    init(versions: @escaping @Sendable () async throws -> Data, accountData: ServerAccountData) {
        self.versions = versions
        self.accountData = accountData
    }

    init(_ client: Client) {
        self.init(
            versions: {
                // With the token: a server may offer a feature to some accounts only.
                let response = try await ClientServerAPI().send(.get, .init(client), "versions", version: nil)
                guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "VERSIONS_HTTP") }
                return response.data
            },
            accountData: ServerAccountData(client))
    }

    func state() async throws(HaloError) -> InviteBlocking {
        do {
            guard try Self.isEnforced(versions: try await versions()) else { return .unsupported }
            return Self.state(try await accountData.content(Self.type))
        } catch { throw ErrorMapper.map(error) }
    }

    func setBlocked(_ blocked: Bool) async throws(HaloError) -> InviteBlocking {
        do {
            guard try Self.isEnforced(versions: try await versions()) else { throw HaloError.unsupported("INVITE_BLOCKING") }
            try await accountData.update(Self.type) { Self.content($0, blocked: blocked) }
            return Self.state(try await accountData.content(Self.type))
        } catch { throw ErrorMapper.map(error) }
    }

    /// Whether the server says it enforces the setting: Matrix 1.18, or the flag servers use before they claim that version.
    /// The flag of the unfinished proposal (`org.matrix.msc4380`) isn't enough: it stands for another account data type.
    static func isEnforced(versions data: Data) throws(HaloError) -> Bool {
        guard let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let versions = body["versions"] as? [String] else {
            throw .internal(code: "VERSIONS_DECODE")
        }
        if (body["unstable_features"] as? [String: Any])?["org.matrix.msc4380.stable"] as? Bool == true { return true }
        return versions.contains { version in
            guard version.hasPrefix("v") else { return false }  // the old `r0.x` names
            let parts = version.dropFirst().split(separator: ".").map { Int($0) }
            guard parts.count == 2, let major = parts[0], let minor = parts[1] else { return false }
            return (major, minor) >= (1, 18)
        }
    }

    static func state(_ content: [String: Any]?) -> InviteBlocking {
        switch content?["default_action"] {
        case nil, is NSNull: .off
        case let action as String where action == "block": .on
        default: .otherRule
        }
    }

    /// The content with only this setting changed; `nil` when it already says so. Allowed is said by leaving the action out.
    static func content(_ current: [String: Any]?, blocked: Bool) -> [String: Any]? {
        guard state(current) != (blocked ? .on : .off) else { return nil }
        var content = current ?? [:]
        content["default_action"] = blocked ? "block" : nil
        return content
    }
}
