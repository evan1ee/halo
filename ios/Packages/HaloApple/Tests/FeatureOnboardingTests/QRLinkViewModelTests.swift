import CoreImage
import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import FeatureOnboarding

private struct FakeCamera: CameraAuthorizing {
    var isCameraAvailable = true
    var status = CameraAuthorizationStatus.authorized
    var grants = true
    func authorizationStatus() -> CameraAuthorizationStatus { status }
    func requestAccess() async -> Bool { grants }
}

@MainActor
@Suite("QRLinkViewModel")
struct QRLinkViewModelTests {
    /// What the screen asked for, in order.
    private final class Calls: Sendable {
        private let list = Mutex<[String]>([])
        var all: [String] { list.withLock { $0 } }
        func add(_ call: String) { list.withLock { $0.append(call) } }
    }

    private let calls = Calls()
    private let signInCode = QRSignInCode(bytes: Data("MATRIX".utf8) + [2, 3, 0xFF])

    private func model(_ side: QRLinkViewModel.Side = .signedInDevice, camera: FakeCamera = FakeCamera(), stillWaiting: Bool = true) -> QRLinkViewModel {
        let calls = calls
        return QRLinkViewModel(
            side: side,
            actions: .init(
                steps: { AsyncStream { $0.finish() } },
                start: { method in calls.add(method == .show ? "show" : "scan") },
                submitDigits: { calls.add("digits \($0)") },
                approvalPageOpened: {
                    calls.add("opened")
                    return stillWaiting
                },
                cancel: { calls.add("cancel") }),
            camera: camera,
            openPage: { calls.add("page \($0.absoluteString)") })
    }

    @Test("scanning asks for the camera first; without it the screen says why, and whether Settings helps")
    func camera() async {
        let allowed = model(camera: FakeCamera(status: .notDetermined))
        await allowed.scanCode()
        #expect(allowed.phase == .scanning && allowed.cameraProblem == nil)

        for (camera, problem) in [
            (FakeCamera(status: .notDetermined, grants: false), QRLinkViewModel.CameraProblem.denied(canOpenSettings: true)),
            (FakeCamera(status: .denied), .denied(canOpenSettings: true)),
            (FakeCamera(isCameraAvailable: false), .unavailable),
        ] {
            let model = model(camera: camera)
            await model.scanCode()
            #expect(model.phase == .intro && model.cameraProblem == problem)
        }
    }

    @Test("another QR code is passed over and named; the sign-in code starts one attempt, however often the camera reports it")
    func scanning() async {
        let model = model()
        await model.scanned(signInCode)
        #expect(calls.all.isEmpty, "nothing is read before the scanner shows")
        await model.scanCode()
        await model.scanned(QRSignInCode(bytes: Data("https://example.org".utf8)))
        #expect(model.phase == .scanning && model.sawOtherCode && calls.all.isEmpty)
        await model.scanned(signInCode)
        await model.scanned(signInCode)
        #expect(calls.all == ["scan"] && model.phase == .step(.starting))
    }

    @Test("a new device shows a code only once a server that can host the exchange was chosen")
    func showing() async {
        let without = model(.newDevice(canShowCode: false))
        await without.showCode()
        #expect(calls.all.isEmpty && without.phase == .intro)
        let with = model(.newDevice(canShowCode: true))
        await with.showCode()
        #expect(calls.all == ["show"])
    }

    @Test("the digits field takes two ASCII digits and nothing else, and is empty for the next attempt")
    func digits() async {
        let model = model()
        model.apply(.enteringDigits)
        for (typed, kept) in [("1", "1"), ("a1b2c3", "12"), ("٣٤", ""), ("07", "07")] {
            model.digits = typed
            #expect(model.digits == kept)
            #expect(model.canSubmitDigits == (kept.count == 2))
        }
        await model.submitDigits()
        #expect(calls.all == ["digits 07"])
        model.apply(.checkingDigits)
        #expect(model.digits == "07")
        model.apply(.failed(.crypto(.verificationFailed)))
        #expect(model.digits.isEmpty)
        await model.submitDigits()
        #expect(calls.all == ["digits 07"], "nothing is sent without two digits")
    }

    @Test("the approval page opens only at that step, and again on request")
    func approval() async throws {
        let model = model()
        await model.openApprovalPage()
        #expect(calls.all.isEmpty)
        let page = try #require(URL(string: "https://auth.example.org/link"))
        model.apply(.approving(page: page, opened: false))
        await model.openApprovalPage()
        model.apply(.approving(page: page, opened: true))
        await model.openApprovalPage()
        #expect(calls.all.filter { $0 == "page https://auth.example.org/link" }.count == 2)
    }

    @Test("the approval page stays closed when the attempt ended before the tap")
    func approvalTooLate() async throws {
        let model = model(stillWaiting: false)
        model.apply(.approving(page: try #require(URL(string: "https://auth.example.org/link")), opened: false))
        await model.openApprovalPage()
        #expect(calls.all == ["opened"])
    }

    @Test("the screen stays on while the camera looks and an attempt runs, and not before or after")
    func screenOn() async {
        let model = model()
        #expect(!model.needsScreenOn)
        await model.scanCode()
        #expect(model.needsScreenOn)
        for step in [QRSignInStep.starting, .showingDigits("07"), .waitingForApproval(userCode: "ABCD"), .syncingKeys] {
            model.apply(step)
            #expect(model.needsScreenOn, "\(step)")
        }
        for step in [QRSignInStep.done, .failed(.cancelled)] {
            model.apply(step)
            #expect(!model.needsScreenOn, "\(step)")
        }
    }

    @Test("a failure is explained for this side and starting over ends the attempt; so does closing the screen")
    func failure() async {
        let model = model()
        model.apply(.starting)
        #expect(model.isRunning)
        model.apply(.failed(.invalidInput("QR_EXPIRED")))
        #expect(!model.isRunning)
        #expect(model.errorMessage?.isEmpty == false && model.errorMessage?.contains("QR_") == false)
        await model.startOver()
        #expect(model.phase == .intro && model.errorMessage == nil)
        await model.close()
        #expect(calls.all == ["cancel", "cancel"])
    }

    @Test("the new device's screen follows the session, up to signed in")
    func session() throws {
        #expect(QRLinkViewModel.step(of: .linking(.syncingKeys, server: nil)) == .syncingKeys)
        #expect(QRLinkViewModel.step(of: .signedOut(failure: nil)) == nil)
        #expect(QRLinkViewModel.step(of: .discovering) == nil)
    }

    @Test("the scanner reads back every byte of the code the other device draws")
    func drawnCode() throws {
        #if canImport(UIKit)
        // The size and the byte values of a real code: prefix, version, intent, key, server address.
        let bytes = Data("MATRIX".utf8) + [2, 4] + Data((0..<32).map { UInt8($0 * 8) }) + [0, 47] + Data("https://matrix.example.org/_synapse/rendezvous/x".utf8)
        let image = try #require(HaloQRCode.image(of: bytes))
        // Enlarged, as on a screen: the detector doesn't find one-pixel modules.
        let large = CIImage(cgImage: image).samplingNearest().transformed(by: .init(scaleX: 10, y: 10))
        let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: CIContext(options: [.useSoftwareRenderer: true]), options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let found = try #require(detector.features(in: large).first as? CIQRCodeFeature)
        let code = try #require(found.symbolDescriptor.flatMap(QRScannerView.Coordinator.code))
        #expect(code.bytes == bytes)
        #endif
    }
}

@MainActor
@Suite("AuthViewModel QR sign-in")
struct AuthViewModelQRTests {
    private func details(qr: Bool) throws -> ServerDetails {
        ServerDetails(homeserverURL: try #require(URL(string: "https://example.org")), supportsPassword: false, supportsOIDC: true,
                      supportsNativeSlidingSync: true, supportsQRSignIn: qr)
    }

    @Test("offered before a server is chosen and on one that supports it; only the latter can show a code")
    func offered() throws {
        let coordinator = SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain())
        let noCamera = AuthViewModel(coordinator: coordinator)
        noCamera.apply(.choosingMethod(try details(qr: false), failure: nil))
        #expect(!noCamera.canSignInWithQR && !noCamera.explainsMissingQR, "no camera was given")
        let model = AuthViewModel(coordinator: coordinator, camera: FakeCamera())
        model.apply(.signedOut(failure: nil))
        #expect(model.canSignInWithQR && !model.explainsMissingQR && model.makeQRSignInViewModel()?.canShowCode == false)
        model.apply(.choosingMethod(try details(qr: true), failure: nil))
        #expect(model.canSignInWithQR && !model.explainsMissingQR && model.makeQRSignInViewModel()?.canShowCode == true)
        model.apply(.choosingMethod(try details(qr: false), failure: nil))
        #expect(!model.canSignInWithQR && model.explainsMissingQR)
    }

    @Test("the sign-in screen stays behind the attempt, and its failure isn't shown there too")
    func behind() throws {
        let model = AuthViewModel(coordinator: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()), camera: FakeCamera())
        let server = try details(qr: true)
        model.apply(.choosingMethod(server, failure: nil))
        let screen = model.screen
        model.apply(.linking(.failed(.forbidden), server: server))
        #expect(model.screen == screen && model.errorMessage == nil)
    }
}
