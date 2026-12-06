import Foundation
import HaloDomain
import HaloFoundation
import Synchronization
import Testing
@testable import HaloPlatform

@Suite("KlipyClient")
struct KlipyClientTests {
    private let client = KlipyClient(appKey: "KEY", customerID: "cid", locale: "de")

    @Test("list URLs put the key in the path and send page, size, customer, filter, query and region")
    func listURL() throws {
        let url = try client.listURL(.stickers, endpoint: "search", query: "happy cat", page: 0)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.host == "api.klipy.com" && components.path == "/api/v1/KEY/stickers/search")
        let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(query == ["page": "1", "per_page": "24", "customer_id": "cid", "content_filter": "medium", "q": "happy cat", "locale": "de"])
    }

    @Test("trending has no q")
    func trendingURL() throws {
        let url = try client.listURL(.gifs, endpoint: "trending", query: nil, page: 3)
        #expect(!url.absoluteString.contains("q=") && url.absoluteString.contains("page=3"))
    }

    @Test("the customer ID is random, then stable")
    func customerID() throws {
        let defaults = try #require(UserDefaults(suiteName: "KlipyClientTests-\(UUID())"))
        let first = KlipyClient.customerID(defaults)
        #expect(UUID(uuidString: first) != nil)
        #expect(KlipyClient.customerID(defaults) == first)
    }

    @Test("no key configured, no client")
    func unconfigured() {
        #expect(KlipyClient.configured(bundle: Bundle(for: Marker.self)) == nil)
    }

    @Test("only KLIPY media URLs are fetched")
    func mediaGuard() async throws {
        let url = try #require(URL(string: "https://example.com/a.gif"))
        await #expect(throws: HaloError.invalidInput("NOT_KLIPY_MEDIA")) { try await client.media(url) }
    }

    @Test("the session keeps nothing on disk and disables cookies and credential storage")
    func ephemeral() {
        let session = KlipyClient.makeSession()
        #expect(session.configuration.urlCache == nil)
        #expect(session.configuration.httpCookieStorage == nil)
        #expect(session.configuration.httpShouldSetCookies == false)
        #expect(session.configuration.urlCredentialStorage == nil)
        #expect(session.configuration.httpAdditionalHeaders == nil)
    }

    @Test("outbound KLIPY requests (trending, search, share, media) carry only allowlisted headers and zero cookies on the wire")
    func outboundRequestsNeverSendCredentials() async throws {
        let key = "KEY-\(UUID().uuidString)"
        let mediaPath = "/\(key).gif"
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [KlipyWireCaptureProtocol.self]
        let session = URLSession(configuration: config)
        let wired = KlipyClient(appKey: key, customerID: "11111111-2222-3333-4444-555555555555", locale: "en", session: session)

        let emptyPage = Data(#"{"result":true,"data":{"data":[],"has_next":false}}"#.utf8)
        let gifBytes = Data([0x47, 0x49, 0x46, 0x38])
        KlipyWireCaptureProtocol.register(marker: key, responseData: emptyPage)
        defer { KlipyWireCaptureProtocol.unregister(marker: key) }

        _ = try await wired.trending(.gifs, page: 1)
        _ = try await wired.search(.stickers, query: "hello", page: 1)
        let rendition = KlipyRendition(url: "https://static.klipy.com\(mediaPath)", width: 100, height: 100, size: 4)
        let item = KlipyItem(slug: "sample-slug", kind: .gifs, title: "Sample", preview: rendition, shared: rendition)
        try await wired.registerShare(item, query: "hello")

        KlipyWireCaptureProtocol.register(marker: key, responseData: gifBytes)
        let media = try await wired.media(try #require(URL(string: "https://static.klipy.com\(mediaPath)")))
        #expect(media == gifBytes)

        let captured = KlipyWireCaptureProtocol.requests(for: key)
        #expect(captured.count == 4)
        for req in captured {
            let headers = Dictionary(uniqueKeysWithValues: (req.allHTTPHeaderFields ?? [:]).map { ($0.key.lowercased(), $0.value) })
            #expect(headers["authorization"] == nil)
            #expect(headers["proxy-authorization"] == nil)
            #expect(headers["cookie"] == nil)
            #expect(!headers.keys.contains { $0.hasPrefix("x-matrix-") })
            if req.httpMethod == "POST" {
                #expect(headers["content-type"]?.lowercased() == "application/json")
            }
            #expect(req.httpShouldHandleCookies == false)
            let urlString = req.url?.absoluteString ?? ""
            #expect(!urlString.lowercased().contains("access_token"))
            #expect(!urlString.contains("syt_"))
        }
    }

    @Test("injected session with auth, cookie, or any arbitrary caller header is blocked before reaching the wire")
    func blocksInjectedSessionCredentialsAndUnexpectedHeaders() async throws {
        for badHeaders: [AnyHashable: Any] in [
            ["Authorization": "Bearer syt_secret_matrix_token"],
            ["Cookie": "session=secret"],
            ["X-Matrix-Token": "abc"],
            ["X-Custom-Token": "arbitrary-opaque-secret"],
            ["X-Unexpected-Header": "1"],
        ] {
            let key = "KEY-\(UUID().uuidString)"
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [KlipyWireCaptureProtocol.self]
            config.httpAdditionalHeaders = badHeaders
            let session = URLSession(configuration: config)
            let wired = KlipyClient(appKey: key, customerID: "cid", locale: "en", session: session)

            KlipyWireCaptureProtocol.register(marker: key, responseData: Data(#"{"result":true,"data":{"data":[],"has_next":false}}"#.utf8))
            defer { KlipyWireCaptureProtocol.unregister(marker: key) }

            await #expect(throws: HaloError.invalidInput("KLIPY_FORBIDDEN_HEADER")) {
                _ = try await wired.trending(.gifs, page: 1)
            }
            await #expect(throws: HaloError.invalidInput("KLIPY_FORBIDDEN_HEADER")) {
                _ = try await wired.search(.gifs, query: "cat", page: 1)
            }
            let rendition = KlipyRendition(url: "https://static.klipy.com/\(key).gif", width: 100, height: 100, size: 4)
            let item = KlipyItem(slug: "slug", kind: .gifs, title: "T", preview: rendition, shared: rendition)
            await #expect(throws: HaloError.invalidInput("KLIPY_FORBIDDEN_HEADER")) {
                try await wired.registerShare(item, query: nil)
            }
            await #expect(throws: HaloError.invalidInput("KLIPY_FORBIDDEN_HEADER")) {
                _ = try await wired.media(try #require(URL(string: "https://static.klipy.com/\(key).gif")))
            }
            #expect(KlipyWireCaptureProtocol.requests(for: key).isEmpty)
        }
    }

    @Test("default-deny validator rejects unexpected request headers, unexpected query params, and Matrix identities/tokens")
    func blocksUnexpectedRequestHeadersQueriesAndMatrixIdentity() async throws {
        let key = "KEY-\(UUID().uuidString)"
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [KlipyWireCaptureProtocol.self]
        let session = URLSession(configuration: config)

        KlipyWireCaptureProtocol.register(marker: key, responseData: Data(#"{"result":true,"data":{"data":[],"has_next":false}}"#.utf8))
        defer { KlipyWireCaptureProtocol.unregister(marker: key) }

        let matrixIDClient = KlipyClient(appKey: key, customerID: "@alice:example.org", locale: "en", session: session)
        await #expect(throws: HaloError.invalidInput("KLIPY_FORBIDDEN_CREDENTIALS")) {
            _ = try await matrixIDClient.trending(.gifs, page: 1)
        }
        let matrixTokenClient = KlipyClient(appKey: key, customerID: "syt_leaked_token", locale: "en", session: session)
        await #expect(throws: HaloError.invalidInput("KLIPY_FORBIDDEN_CREDENTIALS")) {
            _ = try await matrixTokenClient.search(.gifs, query: "hi", page: 1)
        }
        #expect(KlipyWireCaptureProtocol.requests(for: key).isEmpty)

        // Direct request header checks: auth, arbitrary custom header, Content-Type on GET, non-JSON Content-Type on POST
        let cleanSession = KlipyClient.makeSession()
        let apiURL = try #require(URL(string: "https://api.klipy.com/api/v1/KEY/gifs/trending"))

        for (method, name, value) in [
            ("GET", "Authorization", "Bearer syt_abc"),
            ("GET", "X-Custom-Auth", "opaque-token"),
            ("GET", "Content-Type", "application/json"),
            ("POST", "Content-Type", "text/plain"),
            ("POST", "Cookie", "sid=1"),
        ] {
            var badReq = URLRequest(url: apiURL)
            badReq.httpMethod = method
            badReq.setValue(value, forHTTPHeaderField: name)
            #expect(throws: HaloError.invalidInput("KLIPY_FORBIDDEN_HEADER")) {
                _ = try KlipyClient.validateOutgoing(badReq, session: cleanSession)
            }
        }

        // POST with Content-Type: application/json passes
        var validPost = URLRequest(url: apiURL)
        validPost.httpMethod = "POST"
        validPost.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let validatedPost = try KlipyClient.validateOutgoing(validPost, session: cleanSession)
        #expect(validatedPost.httpShouldHandleCookies == false)

        // Unexpected query parameters (access_token or arbitrary custom param) are rejected
        for badQueryURL in [
            "https://api.klipy.com/api/v1/KEY/gifs/trending?access_token=syt_abc",
            "https://api.klipy.com/api/v1/KEY/gifs/trending?token=opaque",
        ] {
            let badReq = URLRequest(url: try #require(URL(string: badQueryURL)))
            #expect(throws: HaloError.invalidInput("KLIPY_FORBIDDEN_QUERY")) {
                _ = try KlipyClient.validateOutgoing(badReq, session: cleanSession)
            }
        }
    }
}

/// Captures outgoing `URLRequest`s at the `URLSession` wire boundary without touching the network or adding headers.
private final class KlipyWireCaptureProtocol: URLProtocol {
    private struct Bucket {
        var responseData: Data
        var requests: [URLRequest] = []
    }
    private static let buckets = Mutex<[String: Bucket]>([:])

    static func register(marker: String, responseData: Data) {
        buckets.withLock { state in
            if var existing = state[marker] {
                existing.responseData = responseData
                state[marker] = existing
            } else {
                state[marker] = Bucket(responseData: responseData)
            }
        }
    }

    static func unregister(marker: String) {
        buckets.withLock { _ = $0.removeValue(forKey: marker) }
    }

    static func requests(for marker: String) -> [URLRequest] {
        buckets.withLock { $0[marker]?.requests ?? [] }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let urlString = request.url?.absoluteString ?? ""
        let data = Self.buckets.withLock { state -> Data in
            for (marker, var bucket) in state where urlString.contains(marker) {
                bucket.requests.append(request)
                state[marker] = bucket
                return bucket.responseData
            }
            return Data()
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class Marker {}

@Suite("KlipyShelfStore")
struct KlipyShelfStoreTests {
    @Test("saves and loads per account, keyed without the Matrix ID")
    func roundTrip() async throws {
        let defaults = try #require(UserDefaults(suiteName: "KlipyShelfStoreTests-\(UUID())"))
        let alice = KlipyShelfStore(account: try UserID("@alice:example.org"), defaults: defaults)
        let bob = KlipyShelfStore(account: try UserID("@bob:example.org"), defaults: defaults)
        #expect(!alice.key.contains("alice") && alice.key != bob.key)
        var shelf = KlipyShelf()
        let rendition = KlipyRendition(url: "https://static.klipy.com/a.gif", width: 1, height: 1, size: 1)
        shelf.toggleFavourite(KlipyItem(slug: "a", kind: .gifs, title: "A", preview: rendition, shared: rendition))
        await alice.save(shelf)
        #expect(await alice.load() == shelf)
        #expect(await bob.load() == KlipyShelf())
    }
}
