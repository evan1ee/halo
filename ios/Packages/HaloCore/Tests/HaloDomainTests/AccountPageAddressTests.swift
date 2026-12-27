import Testing
@testable import HaloDomain

@Suite("AccountPageAddress")
struct AccountPageAddressTests {
    @Test("https opens as given, with its query")
    func secure() {
        let text = "https://account.example.org/account/?action=org.matrix.devices_list"
        #expect(AccountPageAddress.url(text)?.absoluteString == text)
        #expect(AccountPageAddress.url("HTTPS://account.example.org") != nil)
    }

    @Test("anything else is refused, whatever the build", arguments: [
        "http://account.example.org/", "http://127.0.0.1.example.org/", "http://localhost.example.org/", "http://10.0.0.2/",
        "javascript:alert(1)", "file:///etc/passwd", "one.mbm.halo:/callback", "https:///account", "https://", "account.example.org", "",
        "https://account.example.org@evil.example/", "https://user:secret@account.example.org/",
    ])
    func refused(text: String) {
        #expect(AccountPageAddress.url(text) == nil)
        #expect(AccountPageAddress.url(text, allowsLocalHTTP: true) == nil)
    }

    @Test("plain http to this computer needs the development setting", arguments: [
        "http://127.0.0.1:8080/account/", "http://localhost:8080/", "http://mas.localhost/", "http://[::1]:8080/",
    ])
    func local(text: String) {
        #expect(AccountPageAddress.url(text) == nil)
        #expect(AccountPageAddress.url(text, allowsLocalHTTP: true)?.absoluteString == text)
    }
}
