import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

@Suite("QR sign-in: SDK answers in Halo's words")
struct QRSignInMappingTests {
    @Test("what the person can act on keeps its meaning on both sides")
    func errors() {
        #expect(ErrorMapper.map(HumanQrLoginError.Declined as any Error) == .forbidden)
        #expect(ErrorMapper.map(HumanQrLoginError.Expired as any Error) == .invalidInput("QR_EXPIRED"))
        #expect(ErrorMapper.map(HumanQrLoginError.ConnectionInsecure as any Error) == .crypto(.verificationFailed))
        #expect(ErrorMapper.map(HumanQrLoginError.OtherDeviceNotSignedIn as any Error) == .invalidInput("QR_OTHER_SIGNED_OUT"))
        #expect(ErrorMapper.map(HumanQrLoginError.LinkingNotSupported as any Error) == .unsupported("QR_SIGN_IN"))
        #expect(ErrorMapper.map(HumanQrGrantLoginError.OtherDeviceAlreadySignedIn(message: "") as any Error) == .invalidInput("QR_OTHER_SIGNED_IN"))
    }

    @Test("the server's own metadata names where approval pages may be; anything unreadable names none")
    func pages() {
        let metadata = Data(#"{"issuer":"https://auth.example.org/","authorization_endpoint":"https://login.example.org/authorize"}"#.utf8)
        #expect(MatrixDeviceLinkPort.serverPages(metadata) == ["https://auth.example.org/", "https://login.example.org/authorize"])
        #expect(MatrixDeviceLinkPort.serverPages(Data(#"{"issuer":"https://auth.example.org/"}"#.utf8)) == ["https://auth.example.org/"])
        #expect(MatrixDeviceLinkPort.serverPages(Data("<html>".utf8)).isEmpty)
    }
}
