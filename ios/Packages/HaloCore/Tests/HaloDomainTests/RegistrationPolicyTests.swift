import Foundation
import HaloDomain
import HaloFoundation
import Testing

@Suite("RegistrationFlowPolicy")
struct RegistrationPolicyTests {
    @Test("selects shortest supported flow containing completed stages and avoids email on tie")
    func selectFlow() {
        let emailFlow = RegistrationFlow(stages: [.emailIdentity])
        let tokenFlow = RegistrationFlow(stages: [.registrationToken])
        let captchaFlow = RegistrationFlow(stages: [.unsupported("m.login.recaptcha"), .dummy])
        let longFlow = RegistrationFlow(stages: [.terms, .dummy])

        #expect(RegistrationFlowPolicy.selectFlow(from: [captchaFlow, emailFlow, tokenFlow, longFlow], completed: []) == tokenFlow)
        #expect(RegistrationFlowPolicy.selectFlow(from: [captchaFlow, emailFlow, longFlow], completed: [.terms]) == longFlow)
        #expect(RegistrationFlowPolicy.selectFlow(from: [captchaFlow], completed: []) == nil)
    }

    @Test("nextStage skips completed stages and returns nil once finished")
    func nextStage() {
        let flow = RegistrationFlow(stages: [.terms, .registrationToken, .dummy])
        #expect(RegistrationFlowPolicy.nextStage(in: flow, completed: []) == .terms)
        #expect(RegistrationFlowPolicy.nextStage(in: flow, completed: [.terms]) == .registrationToken)
        #expect(RegistrationFlowPolicy.nextStage(in: flow, completed: [.terms, .registrationToken]) == .dummy)
        #expect(RegistrationFlowPolicy.nextStage(in: flow, completed: [.terms, .registrationToken, .dummy]) == nil)
    }

    @Test("unsupportedStageNames returns sorted unique raw names")
    func unsupportedNames() {
        let flows = [
            RegistrationFlow(stages: [.unsupported("m.login.recaptcha"), .unsupported("org.example.custom")]),
            RegistrationFlow(stages: [.unsupported("m.login.recaptcha"), .dummy]),
        ]
        #expect(RegistrationFlowPolicy.unsupportedStageNames(from: flows) == ["m.login.recaptcha", "org.example.custom"])
    }

    @Test("isValidUsername enforces Matrix safe localpart rules")
    func usernameValidation() {
        #expect(RegistrationFlowPolicy.isValidUsername("alice"))
        #expect(RegistrationFlowPolicy.isValidUsername("alice.bob_1=2-3/4+5"))
        #expect(!RegistrationFlowPolicy.isValidUsername(""))
        #expect(!RegistrationFlowPolicy.isValidUsername("Alice"))
        #expect(!RegistrationFlowPolicy.isValidUsername("alice bob"))
        #expect(!RegistrationFlowPolicy.isValidUsername("@alice:example.org"))
        #expect(!RegistrationFlowPolicy.isValidUsername(String(repeating: "a", count: 256)))
    }

    @Test("sensitive registration types redact secrets in description and debugDescription")
    func redaction() {
        let auth = RegistrationStageAuth.registrationToken("super-secret-token")
        let req = RegistrationRequest(
            username: "alice",
            password: "my-secret-password",
            deviceDisplayName: "Halo",
            session: "sess-1",
            stageAuth: auth
        )
        let email = EmailValidationToken(sid: "sid-123", clientSecret: "cs-456", sendAttempt: 1)

        #expect(!auth.description.contains("super-secret-token"))
        #expect(!req.description.contains("my-secret-password"))
        #expect(!req.debugDescription.contains("super-secret-token"))
        #expect(!email.description.contains("cs-456"))
    }

    @Test("HaloErrorCopy covers registration and deactivation specific codes without leaking codes")
    func errorCopy() {
        let registrationCodes = [
            HaloError.invalidInput("USERNAME_TAKEN"),
            .invalidInput("USERNAME_INVALID"),
            .invalidInput("NEW_PASSWORD"),
            .invalidInput("REGISTRATION_TOKEN"),
            .invalidInput("EMAIL_IN_USE"),
            .invalidInput("EMAIL_INVALID"),
            .invalidInput("EMAIL_NOT_VERIFIED"),
            .forbidden,
            .unsupported("NO_OIDC_REGISTRATION"),
            .unsupported("NO_REGISTRATION_TOKEN"),
            .unsupported("ACCOUNT_ALREADY_ADDED"),
        ]
        for error in registrationCodes {
            let text = HaloErrorCopy.message(for: error, during: .register)
            #expect(text.hasSuffix(".") && !text.contains("_"))
        }

        let deactivateWrong = HaloErrorCopy.message(for: .invalidInput("CURRENT_PASSWORD"), during: .deactivateAccount)
        #expect(deactivateWrong.contains("password"))
        let deactivateOIDC = HaloErrorCopy.message(for: .unsupported("ACCOUNT_MANAGED_EXTERNALLY"), during: .deactivateAccount)
        #expect(deactivateOIDC.contains("website"))
    }
}
