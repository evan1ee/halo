import Foundation
import HaloFoundation
import MatrixRustSDK

/// Authenticated calls of the Client-Server API for what the FFI has no call for. The access token is read for each request, sent
/// only to the account's own homeserver, and never logged. When the server refuses an expired token, the SDK is asked to
/// refresh it by making one of its own authenticated requests, then the call is repeated once.
struct ClientServerAPI: Sendable {
    typealias Fetch = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)
    struct Forbidden: Error {}

    enum Method: String { case get = "GET", post = "POST", put = "PUT", delete = "DELETE" }

    struct Response: Sendable {
        let status: Int
        let data: Data

        var json: [String: Any]? { try? JSONSerialization.jsonObject(with: data) as? [String: Any] }
        /// The session of a password challenge. Those come as a 401 too, but not because of the token.
        var authenticationSession: String? { status == 401 ? json?["session"] as? String : nil }
    }

    /// The account the calls are made for.
    struct Access: Sendable {
        let session: @Sendable () throws -> Session
        let refresh: @Sendable () async -> Void

        init(session: @escaping @Sendable () throws -> Session, refresh: @escaping @Sendable () async -> Void) {
            self.session = session
            self.refresh = refresh
        }

        init(_ client: Client) {
            self.init(session: { try client.session() }, refresh: {
                guard let user = try? client.userId() else { return }  // best-effort: without a refresh the repeated call fails with the server's answer
                _ = try? await client.getProfile(userId: user)  // best-effort: a network request of the SDK refreshes an expired token; the repeated call shows whether it did
            })
        }
    }

    let fetch: Fetch

    init(fetch: @escaping Fetch = ClientServerAPI.urlSessionFetch) { self.fetch = fetch }

    /// No disk cache for authenticated responses (they hold room state, device lists and keywords), no cookies, no credential storage.
    static let urlSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        return URLSession(configuration: configuration)
    }()

    static let urlSessionFetch: Fetch = { request in
        var isolated = request
        isolated.httpShouldHandleCookies = false
        let (data, response) = try await urlSession.data(for: isolated)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }

    // MARK: Calls

    /// The server's answer, whatever its status. `path` is percent-encoded and starts after the version (`nil` for a call without one).
    func send(_ method: Method, _ access: Access, _ path: String, query: [URLQueryItem] = [], version: String? = "v3",
              body: [String: Any]? = nil) async throws(HaloError) -> Response {
        let payload: Data?
        do { payload = try body.map { try JSONSerialization.data(withJSONObject: $0) } } catch { throw .internal(code: "REQUEST_ENCODE") }
        let first = try await sendOnce(method, access, path, query: query, version: version, payload: payload)
        guard first.status == 401, first.authenticationSession == nil else { return first }
        await access.refresh()
        return try await sendOnce(method, access, path, query: query, version: version, payload: payload)
    }

    /// An unauthenticated Client-Server request (used for pre-login registration discovery and flows).
    func sendUnauthenticated(_ method: Method, homeserver: URL, _ path: String, query: [URLQueryItem] = [], version: String? = "v3",
                             body: [String: Any]? = nil, timeout: TimeInterval = 20) async throws(HaloError) -> Response {
        let payload: Data?
        do { payload = try body.map { try JSONSerialization.data(withJSONObject: $0) } } catch { throw .internal(code: "REQUEST_ENCODE") }
        do {
            var request = URLRequest(url: try Self.url(homeserver: homeserver.absoluteString, version: version, path: path, query: query), timeoutInterval: timeout)
            request.httpMethod = method.rawValue
            if let payload {
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = payload
            }
            let (data, response) = try await fetch(request)
            return Response(status: response.statusCode, data: data)
        } catch {
            throw ErrorMapper.map(error)
        }
    }

    /// The response body, `nil` for 404 (no such state or account data), an error for anything else that isn't 200.
    func get(_ client: Client, _ path: String, query: [URLQueryItem] = [], version: String = "v3") async throws -> Data? {
        let response = try await send(.get, Access(client), path, query: query, version: version)
        switch response.status {
        case 200: return response.data
        case 404: return nil
        case 403: throw Forbidden()
        default: throw URLError(.badServerResponse)
        }
    }

    /// A POST the server accepts only with the account's password: it answers the first request with a challenge, and the same
    /// request with the password answers that.
    func postWithPassword(_ access: Access, _ path: String, body: [String: Any], password: String) async throws(HaloError) {
        let first = try await send(.post, access, path, body: body)
        if first.status == 200 { return }
        guard let challenge = first.authenticationSession else { throw Self.passwordError(first) }
        let user: String
        do { user = try access.session().userId } catch { throw ErrorMapper.map(error) }
        var proven = body
        proven["auth"] = ["type": "m.login.password", "session": challenge, "identifier": ["type": "m.id.user", "user": user], "password": password] as [String: Any]
        let second = try await send(.post, access, path, body: proven)
        guard second.status == 200 else { throw Self.passwordError(second) }
    }

    private func sendOnce(_ method: Method, _ access: Access, _ path: String, query: [URLQueryItem], version: String?, payload: Data?) async throws(HaloError) -> Response {
        do {
            let session = try access.session()
            var request = URLRequest(url: try Self.url(homeserver: session.homeserverUrl, version: version, path: path, query: query), timeoutInterval: 20)
            request.httpMethod = method.rawValue
            request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")  // l10n:exempt: HTTP header
            if let payload {
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = payload
            }
            let (data, response) = try await fetch(request)
            return Response(status: response.statusCode, data: data)
        } catch {
            throw ErrorMapper.map(error)
        }
    }

    static func url(homeserver: String, version: String?, path: String, query: [URLQueryItem]) throws -> URL {
        guard var components = URLComponents(string: homeserver), components.scheme == "https" || components.scheme == "http" else { throw URLError(.badURL) }
        var base = components.percentEncodedPath
        while base.hasSuffix("/") { base.removeLast() }
        components.percentEncodedPath = base + "/_matrix/client/" + (version.map { $0 + "/" } ?? "") + path
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw URLError(.badURL) }
        return url
    }

    static func escape(_ component: String) -> String {
        component.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? component
    }

    // MARK: Errors

    /// What a status other than success means; `code` names the call when it is none of the usual ones.
    static func error(status: Int, code: String) -> HaloError {
        switch status {
        case 401: .unauthorized(soft: false)
        case 403: .forbidden
        case 404: .notFound
        case 429, 500...599: .network(retryable: true)
        default: .internal(code: code)
        }
    }

    static func passwordError(_ response: Response) -> HaloError {
        switch (response.status, response.json?["errcode"] as? String) {
        // The token is refused, not the password: never ask someone to type a correct password again.
        case (401, "M_UNKNOWN_TOKEN"), (401, "M_MISSING_TOKEN"): .unauthorized(soft: false)
        case (401, _), (403, "M_FORBIDDEN"): .invalidInput("CURRENT_PASSWORD")
        case (400, "M_WEAK_PASSWORD"), (400, "M_PASSWORD_TOO_SHORT"), (400, "M_PASSWORD_NO_DIGIT"), (400, "M_PASSWORD_NO_UPPERCASE"),
             (400, "M_PASSWORD_NO_LOWERCASE"), (400, "M_PASSWORD_NO_SYMBOL"), (400, "M_PASSWORD_IN_DICTIONARY"):
            .invalidInput("NEW_PASSWORD")
        case (404, _): .internal(code: "PASSWORD_HTTP")
        case (let status, _): error(status: status, code: "PASSWORD_HTTP")
        }
    }
}

/// Changing account data that holds more than the one value being changed. `Client.accountData` answers from the SDK's store,
/// which is empty until the first sync is stored (seconds on a large account) and behind a write until sync echoes it, so
/// writing back a change of that copy drops everything the server had. The base is therefore read from the server, and
/// nothing is written when it can't be read.
struct ServerAccountData: Sendable {
    /// The server's content of a type; `nil` when there is none.
    let read: @Sendable (_ type: String) async throws -> Data?
    let write: @Sendable (_ type: String, _ content: String) async throws -> Void

    init(read: @escaping @Sendable (String) async throws -> Data?, write: @escaping @Sendable (String, String) async throws -> Void) {
        self.read = read
        self.write = write
    }

    init(_ client: Client, fetch: @escaping ClientServerAPI.Fetch = ClientServerAPI.urlSessionFetch) {
        self.init(
            read: { type in
                let user = ClientServerAPI.escape(try client.session().userId)
                return try await ClientServerAPI(fetch: fetch).get(client, "user/\(user)/account_data/\(ClientServerAPI.escape(type))")
            },
            write: { type, content in try await client.setAccountData(eventType: type, content: content) })
    }

    /// The server's content; throws when it can't be read or isn't a JSON object (never taken for "nothing there").
    func content(_ type: String) async throws -> [String: Any]? {
        guard let data = try await read(type) else { return nil }
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw HaloError.internal(code: "ACCOUNT_DATA_MALFORMED")
        }
        return object
    }

    /// Writes `change` of the server's content; `nil` from `change` leaves it alone.
    func update(_ type: String, _ change: ([String: Any]?) throws -> [String: Any]?) async throws {
        guard let updated = try change(try await content(type)) else { return }
        try await write(type, String(decoding: try JSONSerialization.data(withJSONObject: updated, options: [.sortedKeys]), as: UTF8.self))
    }

    /// For reading only: the SDK's copy (works offline), or the server's while the store has none. Throws when neither is known.
    func storedOrServer(_ type: String, _ client: Client) async throws -> Data? {
        if let json = try await client.accountData(eventType: type) { return Data(json.utf8) }
        return try await read(type)
    }
}
