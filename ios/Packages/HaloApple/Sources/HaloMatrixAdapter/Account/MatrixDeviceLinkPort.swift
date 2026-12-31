import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// `DeviceLinkPort` over the SDK's `GrantLoginWithQrCodeHandler` (MSC4108).
public actor MatrixDeviceLinkPort: DeviceLinkPort {
    private let session: MatrixSessionPort
    private let api: ClientServerAPI
    private let allowsLocalHTTP: Bool
    private var attempt: QRSignInAttempt?

    /// `allowsLocalHTTP` is for builds that may talk plain `http` to a development server on this computer.
    public init(session: MatrixSessionPort, allowsLocalHTTP: Bool) {
        self.init(session: session, api: ClientServerAPI(), allowsLocalHTTP: allowsLocalHTTP)
    }

    init(session: MatrixSessionPort, api: ClientServerAPI, allowsLocalHTTP: Bool) {
        self.session = session
        self.api = api
        self.allowsLocalHTTP = allowsLocalHTTP
    }

    public func isSupported() async -> Bool {
        guard let client = try? await session.signedInClient() else { return false }  // best-effort: without a session there is nothing to offer
        return (try? await client.checkQrGrantLoginSupport()) == .scanAndGenerate  // best-effort: offered only when the server says so
    }

    public func link(_ method: QRSignInMethod, onStep: @escaping @Sendable (QRSignInStep) -> Void) async throws(HaloError) {
        attempt?.cancel()
        let attempt = QRSignInAttempt()
        self.attempt = attempt
        defer { if self.attempt === attempt { self.attempt = nil } }

        let client = try await session.signedInClient()
        do {
            guard try await client.checkQrGrantLoginSupport() == .scanAndGenerate else { throw HaloError.unsupported("QR_SIGN_IN") }
        } catch { throw ErrorMapper.map(error) }
        guard client.encryption().verificationState() == .verified else { throw .crypto(.unverifiedDevice) }
        // Read before the other device is involved: its page is refused unless the server's own metadata names that origin.
        let serverPages = try await serverPages(client)

        let refused = Mutex(false)
        let allowsLocalHTTP = allowsLocalHTTP
        let onApproval: @Sendable (String, ContinuationMessageSender) -> Void = { text, sender in
            guard let page = QRApprovalPage.url(text, serverPages: serverPages, allowsLocalHTTP: allowsLocalHTTP) else {
                refused.withLock { $0 = true }
                attempt.cancel()
                return
            }
            attempt.expectApproval(sender)
            onStep(.approving(page: page, opened: false))
        }

        do {
            let handler = client.newGrantLoginWithQrCodeHandler()
            let task: GrantLoginWithQrCodeTask
            switch method {
            case .scan(let code):
                let data = try QRSignInAttempt.code(code, from: .login)
                task = try handler.scan(qrCodeData: data, progressListener: ScannedApprovalProgress(onStep: onStep, onApproval: onApproval))
            case .show:
                task = try handler.generate(progressListener: ShownApprovalProgress(attempt: attempt, onStep: onStep, onApproval: onApproval))
            }
            attempt.started { task.cancel() }
            try await task.wait()
        } catch {
            if refused.withLock({ $0 }) { throw .invalidInput("QR_APPROVAL_PAGE") }
            throw attempt.isCancelled ? .cancelled : ErrorMapper.map(error)
        }
    }

    public func submitDigits(_ digits: UInt8) async throws(HaloError) {
        guard let attempt else { throw .invalidInput("QR_NOT_WAITING") }
        try await attempt.send(digits: digits)
    }

    public func approvalPageOpened() async throws(HaloError) {
        guard let attempt else { throw .invalidInput("QR_NOT_WAITING") }
        try await attempt.approvalPageOpened()
    }

    public func cancel() async { attempt?.cancel() }

    private func serverPages(_ client: Client) async throws(HaloError) -> [String] {
        let response = try await api.send(.get, .init(client), "auth_metadata", version: "v1")
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "AUTH_METADATA_HTTP") }
        return Self.serverPages(response.data)
    }

    /// Where the account's authorization server shows its pages.
    static func serverPages(_ metadata: Data) -> [String] {
        struct Metadata: Decodable {
            let issuer: String?
            let authorization_endpoint: String?
        }
        guard let metadata = try? JSONDecoder().decode(Metadata.self, from: metadata) else { return [] }
        return [metadata.issuer, metadata.authorization_endpoint].compactMap(\.self)
    }
}
