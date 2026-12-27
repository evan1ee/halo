import HaloDomain
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

@Suite("MatrixAccountPagePort")
struct AccountPagePortTests {
    @Test("each page asks for its own action; a device page only shows the device, it never signs it out")
    func actions() {
        #expect(MatrixAccountPagePort.action(.profile) == .profile)
        #expect(MatrixAccountPagePort.action(.devices) == .devicesList)
        #expect(MatrixAccountPagePort.action(.device("ABC")) == .deviceView(deviceId: "ABC"))
        #expect(MatrixAccountPagePort.action(.deactivate) == .accountDeactivate)
    }
}
