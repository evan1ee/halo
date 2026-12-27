import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Drives the in-app account registration flow for a discovered homeserver.
@MainActor @Observable
public final class RegistrationViewModel {
    public enum Phase: Equatable {
        case probing
        case credentials
        case stage(RegistrationStage)
        case submitting
        case oidcReady
        case externalBrowser(URL)
        case unsupportedStages([String], URL?)
        case disabled
        case failed(String)
        case completed
    }

    public enum UsernameStatus: Equatable {
        case idle
        case checking
        case available
        case taken
        case invalid
    }

    public let server: ServerDetails
    public var host: String { server.homeserverURL.host() ?? server.homeserverURL.absoluteString }

    public private(set) var phase: Phase = .probing
    public private(set) var errorMessage: String?
    public private(set) var challenge: RegistrationChallenge?
    public private(set) var activeFlow: RegistrationFlow?
    public private(set) var usernameStatus: UsernameStatus = .idle
    public private(set) var tokenCheckPassed: Bool?
    public private(set) var emailTokenSent = false
    public private(set) var isCheckingUsername = false
    public private(set) var isWorking = false

    public var username = "" {
        didSet {
            if username != oldValue {
                usernameStatus = .idle
            }
        }
    }
    public var password = ""
    public var confirmPassword = ""
    public var registrationToken = "" {
        didSet {
            if registrationToken != oldValue {
                tokenCheckPassed = nil
            }
        }
    }
    public var acceptedTerms = false
    public var email = ""

    private let port: any RegistrationPort
    private let coordinator: SessionCoordinator
    private let onCreateWithOIDC: (@MainActor () async -> Void)?
    private let deviceDisplayName: String
    private var emailToken: EmailValidationToken?
    private var emailClientSecret: String?
    private var emailSendAttempt = 0

    public init(
        server: ServerDetails,
        port: any RegistrationPort,
        coordinator: SessionCoordinator,
        deviceDisplayName: String = "Halo (iPhone)",  // l10n:exempt: device name stored on the server
        onCreateWithOIDC: (@MainActor () async -> Void)? = nil
    ) {
        self.server = server
        self.port = port
        self.coordinator = coordinator
        self.deviceDisplayName = deviceDisplayName
        self.onCreateWithOIDC = onCreateWithOIDC
    }

    public var termsDocuments: [RegistrationTermDocument] {
        challenge?.terms ?? []
    }

    public var trimmedUsername: String {
        username.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var canContinueFromCredentials: Bool {
        let user = trimmedUsername
        guard RegistrationFlowPolicy.isValidUsername(user),
              usernameStatus != .taken,
              password.count >= RegistrationFlowPolicy.minimumPasswordLength,
              confirmPassword == password else {
            return false
        }
        return !isWorking
    }

    public func start() async {
        phase = .probing
        errorMessage = nil
        do throws(HaloError) {
            let probe = try await port.probe(on: server)
            switch probe {
            case .passwordUIAA(let challenge):
                self.challenge = challenge
                self.activeFlow = RegistrationFlowPolicy.selectFlow(from: challenge.flows, completed: challenge.completed)
                phase = .credentials
            case .oidcCreateAccount:
                phase = .oidcReady
            case .externalBrowser(let url):
                phase = .externalBrowser(url)
            case .requiresUnsupportedStage(let stages, let fallbackURL):
                phase = .unsupportedStages(stages, fallbackURL)
            case .disabled:
                phase = .disabled
            }
        } catch {
            phase = .failed(HaloErrorCopy.message(for: error, during: .register))
        }
    }

    public func checkUsernameAvailability() async {
        let user = trimmedUsername
        guard RegistrationFlowPolicy.isValidUsername(user) else {
            usernameStatus = .invalid
            return
        }
        isCheckingUsername = true
        usernameStatus = .checking
        errorMessage = nil
        defer { isCheckingUsername = false }
        do throws(HaloError) {
            let available = try await port.isUsernameAvailable(user, on: server)
            usernameStatus = available ? .available : .taken
        } catch {
            if case .invalidInput("USERNAME_INVALID") = error {
                usernameStatus = .invalid
            } else {
                usernameStatus = .idle
                errorMessage = HaloErrorCopy.message(for: error, during: .register)
            }
        }
    }

    public func continueFromCredentials() async {
        guard canContinueFromCredentials, let challenge else { return }
        errorMessage = nil
        let flow = activeFlow ?? RegistrationFlowPolicy.selectFlow(from: challenge.flows, completed: challenge.completed)
        guard let flow, let next = RegistrationFlowPolicy.nextStage(in: flow, completed: challenge.completed) else {
            phase = .unsupportedStages(RegistrationFlowPolicy.unsupportedStageNames(from: challenge.flows), nil)
            return
        }
        activeFlow = flow
        if next == .dummy {
            await submitStageAuth(.dummy)
        } else {
            phase = .stage(next)
        }
    }

    public func checkRegistrationToken() async {
        let token = registrationToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do throws(HaloError) {
            let valid = try await port.isRegistrationTokenValid(token, on: server)
            tokenCheckPassed = valid
            if !valid {
                errorMessage = HaloErrorCopy.message(for: .invalidInput("REGISTRATION_TOKEN"), during: .register)
            }
        } catch {
            if case .unsupported("NO_REGISTRATION_TOKEN") = error {
                tokenCheckPassed = nil
            } else {
                errorMessage = HaloErrorCopy.message(for: error, during: .register)
            }
        }
    }

    public func submitRegistrationToken() async {
        let token = registrationToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return }
        await submitStageAuth(.registrationToken(token))
    }

    public func submitTerms() async {
        guard acceptedTerms else { return }
        await submitStageAuth(.terms)
    }

    public func sendEmailVerification() async {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        let secret = emailClientSecret ?? UUID().uuidString
        emailClientSecret = secret
        emailSendAttempt += 1
        do throws(HaloError) {
            let token = try await port.requestEmailToken(
                email: trimmedEmail,
                clientSecret: secret,
                sendAttempt: emailSendAttempt,
                on: server
            )
            emailToken = token
            emailTokenSent = true
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .register)
        }
    }

    public func confirmEmailVerification() async {
        guard let emailToken else { return }
        await submitStageAuth(.emailIdentity(sid: emailToken.sid, clientSecret: emailToken.clientSecret))
    }

    public func startOIDCRegistration() async {
        await onCreateWithOIDC?()
    }

    public func resetSensitiveFields() {
        password = ""
        confirmPassword = ""
        registrationToken = ""
        email = ""
        emailToken = nil
        emailClientSecret = nil
        emailTokenSent = false
        tokenCheckPassed = nil
        acceptedTerms = false
    }

    private func submitStageAuth(_ stageAuth: RegistrationStageAuth) async {
        guard let challenge else { return }
        isWorking = true
        errorMessage = nil
        let previousStage = phase
        phase = .submitting
        defer { isWorking = false }
        let request = RegistrationRequest(
            username: trimmedUsername,
            password: password,
            deviceDisplayName: deviceDisplayName,
            session: challenge.session,
            stageAuth: stageAuth
        )
        do throws(HaloError) {
            let result = try await port.submitStage(request, on: server)
            switch result {
            case .needsStage(let nextChallenge):
                self.challenge = nextChallenge
                let nextFlow = RegistrationFlowPolicy.selectFlow(from: nextChallenge.flows, completed: nextChallenge.completed)
                self.activeFlow = nextFlow
                if let nextFlow, let next = RegistrationFlowPolicy.nextStage(in: nextFlow, completed: nextChallenge.completed) {
                    if next == .dummy {
                        await submitStageAuth(.dummy)
                    } else {
                        phase = .stage(next)
                    }
                } else {
                    phase = .unsupportedStages(RegistrationFlowPolicy.unsupportedStageNames(from: nextChallenge.flows), nil)
                }
            case .completed(let session):
                if let adoptionError = await coordinator.adoptRegisteredSession(session) {
                    phase = previousStage
                    errorMessage = HaloErrorCopy.message(for: adoptionError, during: .register)
                } else {
                    resetSensitiveFields()
                    phase = .completed
                }
            }
        } catch {
            if case .invalidInput("USERNAME_TAKEN") = error {
                usernameStatus = .taken
                phase = .credentials
            } else if case .invalidInput("USERNAME_INVALID") = error {
                usernameStatus = .invalid
                phase = .credentials
            } else if case .invalidInput("NEW_PASSWORD") = error {
                phase = .credentials
            } else {
                phase = previousStage
            }
            errorMessage = HaloErrorCopy.message(for: error, during: .register)
        }
    }
}
