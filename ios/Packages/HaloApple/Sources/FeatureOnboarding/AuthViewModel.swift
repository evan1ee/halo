import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Drives the sign-in flow from `SessionCoordinator`. No logic
/// beyond mapping coordinator state to what the screens show.
@MainActor @Observable
public final class AuthViewModel {
    public enum Screen: Equatable {
        case launching
        case server
        case credentials(host: String, supportsPassword: Bool, supportsOIDC: Bool)
        case discovering
        case authenticating(host: String, supportsPassword: Bool, supportsOIDC: Bool)
        case signingOut
        /// The stored session couldn't be restored for a reason that may pass; the user can retry.
        case restoreFailed
        case signedIn
        case softLoggedOut
    }

    private var lastMethod: (host: String, supportsPassword: Bool, supportsOIDC: Bool)?
    private var currentServer: ServerDetails?
    private var pendingLocalpart: String?

    /// Where someone without an account can find a provider: a community-run list.
    static let providerListURL = URL(string: "https://servers.joinmatrix.org/")

    public private(set) var screen: Screen = .launching
    /// A short, user-facing explanation of the last failure; `nil` if there is none.
    public private(set) var errorMessage: String?
    /// The stored session can't be restored because Halo's saved data is damaged: the screen offers a reset that says what is lost.
    public private(set) var storeIsDamaged = false
    public private(set) var userLabel: String?

    public var server = ""
    public var username = ""
    public var password = ""

    public var canSubmitServer: Bool { !server.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    public var canSubmitCredentials: Bool { !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty }
    public var canCreateAccount: Bool { registrationPort != nil && currentServer != nil }

    private let coordinator: SessionCoordinator
    private let registrationPort: (any RegistrationPort)?
    /// Presents the OIDC authorization URL in `ASWebAuthenticationSession` and returns the callback URL, or `nil` if cancelled.
    public var runWebAuth: (@MainActor (URL) async -> URL?)?
    private let camera: (any CameraAuthorizing)?
    private var observation: Task<Void, Never>?

    public init(
        coordinator: SessionCoordinator,
        registrationPort: (any RegistrationPort)? = nil,
        runWebAuth: (@MainActor (URL) async -> URL?)? = nil,
        camera: (any CameraAuthorizing)? = nil
    ) {
        self.coordinator = coordinator
        self.registrationPort = registrationPort
        self.runWebAuth = runWebAuth
        self.camera = camera
    }

    isolated deinit { observation?.cancel() }

    /// Starts observing and restores a stored session. Call once when the root view appears.
    public func start() async {
        if observation == nil {
            let states = await coordinator.states()
            observation = Task { [weak self] in
                for await state in states { self?.apply(state) }
            }
        }
        await coordinator.start()
    }

    /// Finds the server of what was typed: a full address (`@you:example.org`), whose name then fills the username once discovered, or a server.
    public func submitServer() async {
        let typed = server.trimmingCharacters(in: .whitespacesAndNewlines)
        if let address = try? UserID(typed) {  // best-effort: anything but an address is taken as a server
            pendingLocalpart = address.localpart
            await coordinator.discover(server: address.serverName)
        } else {
            pendingLocalpart = nil
            await coordinator.discover(server: typed)
        }
    }

    public func changeServer() async {
        username = ""
        password = ""
        pendingLocalpart = nil
        lastMethod = nil
        currentServer = nil
        await coordinator.changeServer()
    }

    public func makeRegistrationViewModel() -> RegistrationViewModel? {
        guard let registrationPort, let currentServer else { return nil }
        return RegistrationViewModel(
            server: currentServer,
            port: registrationPort,
            coordinator: coordinator,
            onCreateWithOIDC: { [weak self] in
                await self?.createAccountWithOIDC()
            }
        )
    }

    /// Whether to offer the QR sign-in here: before a server is chosen (a scanned code names its own), or on one that supports it.
    public var canSignInWithQR: Bool { camera != nil && (currentServer?.supportsQRSignIn ?? true) }

    /// The chosen server can't do it: the sign-in screen says what it would need.
    var explainsMissingQR: Bool { camera != nil && currentServer?.supportsQRSignIn == false }

    public func makeQRSignInViewModel() -> QRLinkViewModel? {
        guard let camera else { return nil }
        return QRLinkViewModel(signingIn: coordinator, canShowCode: currentServer?.supportsQRSignIn == true, camera: camera)
    }

    /// Starts OIDC / OAuth 2.0 account creation via the injected `runWebAuth` presenter.
    public func createAccountWithOIDC() async {
        guard let url = await coordinator.beginOAuthRegistration() else { return }
        guard let presenter = runWebAuth else {
            await coordinator.cancelOAuth()
            return
        }
        if let callback = await presenter(url) {
            await coordinator.completeOAuth(callbackURL: callback)
        } else {
            await coordinator.cancelOAuth()
        }
    }

    public func submitCredentials() async {
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = password
        await coordinator.loginPassword(username: user, password: secret)
    }

    /// Starts OIDC / OAuth 2.0 sign-in via the injected `runWebAuth` presenter.
    public func signInWithOIDC() async {
        guard let url = await coordinator.beginOAuth() else { return }
        guard let presenter = runWebAuth else {
            await coordinator.cancelOAuth()
            return
        }
        if let callback = await presenter(url) {
            await coordinator.completeOAuth(callbackURL: callback)
        } else {
            await coordinator.cancelOAuth()
        }
    }

    public func retryRestore() async { await coordinator.retryRestore() }
    public func signOut() async { await coordinator.logout() }

    func apply(_ state: SessionCoordinator.State) {
        switch state {
        case .launching, .restoring:
            screen = .launching
            errorMessage = nil
        case .signedOut(let failure):
            let wasLaunching = screen == .launching
            screen = .server
            username = ""
            if failure != nil || !wasLaunching {
                pendingLocalpart = nil
            }
            lastMethod = nil
            currentServer = nil
            errorMessage = failure.map { HaloErrorCopy.message(for: $0, during: .findServer) }
        case .discovering:
            screen = .discovering
            errorMessage = nil
        case .authenticating:
            let method = lastMethod ?? (host: server.trimmingCharacters(in: .whitespacesAndNewlines), supportsPassword: true, supportsOIDC: false)
            screen = .authenticating(host: method.host, supportsPassword: method.supportsPassword, supportsOIDC: method.supportsOIDC)
            errorMessage = nil
        case .linking:
            // `QRLinkView` shows the attempt, also its failure; the screen it was opened from stays behind it.
            errorMessage = nil
        case .signingOut:
            screen = .signingOut
            errorMessage = nil
        case .choosingMethod(let details, let failure):
            let host = details.homeserverURL.host() ?? ""
            currentServer = details
            lastMethod = (host: host, supportsPassword: details.supportsPassword, supportsOIDC: details.supportsOIDC)
            if let pendingLocalpart {
                username = pendingLocalpart
                self.pendingLocalpart = nil
            }
            screen = .credentials(
                host: host,
                supportsPassword: details.supportsPassword,
                supportsOIDC: details.supportsOIDC)
            errorMessage = failure.map { HaloErrorCopy.message(for: $0, during: .signIn) }
        case .restoreFailed(let failure):
            screen = .restoreFailed
            storeIsDamaged = failure == .storage(.corrupted)
            errorMessage = storeIsDamaged ? nil : HaloErrorCopy.message(for: failure, during: .findServer)
        case .ready(let user):
            screen = .signedIn
            errorMessage = nil
            username = ""
            password = ""
            pendingLocalpart = nil
            lastMethod = nil
            currentServer = nil
            userLabel = user.rawValue
        case .softLoggedOut:
            screen = .softLoggedOut
        }
    }
}
