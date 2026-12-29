import Foundation
import HaloFoundation
import Testing
@testable import HaloDomain

@Suite("QR sign-in rules")
struct QRSignInModelsTests {
    @Test("the approval page must be on an origin the account's own server names")
    func approvalPage() {
        let pages = ["https://auth.example.org/", "https://login.example.org:8443/authorize"]
        for good in ["https://auth.example.org/link?code=AB", "https://AUTH.example.org:443/link", "https://login.example.org:8443/x"] {
            #expect(QRApprovalPage.url(good, serverPages: pages) != nil, "\(good)")
        }
        for bad in ["https://auth.example.org.evil.net/link", "https://evil.net/https://auth.example.org/", "http://auth.example.org/link",
                    "https://auth.example.org:444/link", "https://auth.example.org@evil.net/", "https://user:pw@auth.example.org/",
                    "javascript:alert(1)", "one.mbm.halo:/x", ""] {
            #expect(QRApprovalPage.url(bad, serverPages: pages) == nil, "\(bad)")
        }
        #expect(QRApprovalPage.url("https://auth.example.org/", serverPages: []) == nil)
    }

    @Test("plain http only to this computer, and only where a build allows it")
    func localPage() {
        let pages = ["http://127.0.0.1:8080/"]
        #expect(QRApprovalPage.url("http://127.0.0.1:8080/link", serverPages: pages) == nil)
        #expect(QRApprovalPage.url("http://127.0.0.1:8080/link", serverPages: pages, allowsLocalHTTP: true) != nil)
        #expect(QRApprovalPage.url("http://127.0.0.1:9090/link", serverPages: pages, allowsLocalHTTP: true) == nil)
    }

    @Test("two ASCII digits, nothing else; a leading zero counts")
    func digits() {
        #expect(QRCheckDigits.value("07") == 7)
        #expect(QRCheckDigits.value("99") == 99)
        for wrong in ["", "7", "007", "+7", "-1", " 7", "a1", "٠٧"] { #expect(QRCheckDigits.value(wrong) == nil, "\(wrong)") }
    }

    @Test("a code never shows its contents in a log")
    func redacted() {
        #expect("\(QRSignInCode(bytes: Data("MATRIX".utf8)))" == "QRSignInCode(<redacted>)")
        #expect(String(reflecting: QRSignInCode(bytes: Data("MATRIX".utf8))) == "QRSignInCode(<redacted>)")
    }

    // MARK: Reading the code's data

    /// Packs (value, bit count) pairs the way a QR code does, filled up to whole bytes.
    private func pack(_ fields: [(Int, Int)]) -> Data {
        var bits = fields.flatMap { value, count in (0..<count).reversed().map { UInt8(value >> $0 & 1) } }
        while bits.count % 8 != 0 { bits.append(0) }
        return Data(stride(from: 0, to: bits.count, by: 8).map { start in bits[start..<start + 8].reduce(0) { $0 << 1 | $1 } })
    }

    @Test("bytes come out unchanged, with the count's size of small and large codes")
    func byteMode() {
        let content: [UInt8] = [0x00, 0xFF, 0x80, 0x4D]
        let fields = content.map { (Int($0), 8) }
        #expect(QRPayloadReader.bytes(payload: pack([(4, 4), (4, 8)] + fields + [(0, 4)]), version: 9) == Data(content))
        #expect(QRPayloadReader.bytes(payload: pack([(4, 4), (4, 16)] + fields + [(0, 4)]), version: 10) == Data(content))
    }

    @Test("a code split into text, digits and bytes is put together again")
    func mixedModes() {
        // "AC-42" is the standard's own example; 01234567 its example for digits.
        let text: [(Int, Int)] = [(2, 4), (5, 9), (0b00111001110, 11), (0b11100111001, 11), (0b000010, 6)]
        let digits: [(Int, Int)] = [(1, 4), (8, 10), (0b0000001100, 10), (0b0101011001, 10), (0b1000011, 7)]
        let characterSet: [(Int, Int)] = [(7, 4), (26, 8)]
        let payload = pack(text + digits + characterSet + [(4, 4), (1, 8), (0xFE, 8), (0, 4)])
        #expect(QRPayloadReader.bytes(payload: payload, version: 1) == Data("AC-4201234567".utf8) + Data([0xFE]))
    }

    @Test("damaged data is refused, never guessed or read past its end")
    func damaged() {
        #expect(QRPayloadReader.bytes(payload: pack([(4, 4), (200, 8), (1, 8)]), version: 1) == nil, "says more than it has")
        #expect(QRPayloadReader.bytes(payload: pack([(8, 4), (1, 8)]), version: 1) == nil, "Kanji")
        #expect(QRPayloadReader.bytes(payload: pack([(1, 4), (3, 10), (1023, 10)]), version: 1) == nil, "not three digits")
        #expect(QRPayloadReader.bytes(payload: Data([0x40]), version: 0) == nil)
        for length in 0..<40 { _ = QRPayloadReader.bytes(payload: Data(repeating: 0x71, count: length), version: 40) }
    }

    @Test("both sides have their own words, and no code reaches the screen", arguments: [
        HaloError.invalidInput("QR_CODE"), .invalidInput("QR_OTHER_SIGNED_OUT"), .invalidInput("QR_OTHER_SIGNED_IN"), .invalidInput("QR_EXPIRED"),
        .invalidInput("QR_APPROVAL_PAGE"), .crypto(.verificationFailed), .crypto(.unverifiedDevice), .crypto(.missingKeys), .invalidInput("QR_OTHER_ACCOUNT"), .forbidden, .unsupported("QR_SIGN_IN"),
        .internal(code: "QR_UNKNOWN"),
    ])
    func copy(error: HaloError) {
        for activity in [HaloErrorCopy.Activity.signInWithQR, .linkDevice] {
            let text = HaloErrorCopy.message(for: error, during: activity)
            #expect(!text.contains("QR_") && text != HaloErrorCopy.message(for: error), "\(error.code): \(text)")
        }
    }
}
