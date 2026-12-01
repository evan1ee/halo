import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

private let linkEnv = ProcessInfo.processInfo.environment
private let linkConfigured = linkEnv["HALO_DEV_SERVER"] != nil && linkEnv["HALO_DEV_USER"] != nil && linkEnv["HALO_DEV_PASSWORD"] != nil

/// Link previews through the homeserver (M20-17, D148, MEDIA §3). `infra/dev` runs with `url_preview_enabled` and 127.0.0.1
/// whitelisted, so the server previews its own static page (`/_matrix/static/`, titled "Synapse is running") without any outside
/// network: `scripts/contract-test.sh LinkPreviewContractTests/previewOfALocalPage`.
@Suite("Link previews against infra/dev (M20-17)", .serialized, .cleansUp, .enabled(if: linkConfigured, "needs HALO_DEV_SERVER/USER/PASSWORD"))
struct LinkPreviewContractTests {
    private func signIn() async throws -> MatrixSessionPort {
        let server = try #require(linkEnv["HALO_DEV_SERVER"])
        let session = MatrixSessionPort(baseDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("halo-linkpreview-\(UUID().uuidString)"))
        Cleanup.current.add { try? await session.logout() }
        let details = try await session.loginDetails(server: server)
        _ = try await session.loginPassword(
            PasswordCredentials(
                username: try #require(linkEnv["HALO_DEV_USER"]), password: try #require(linkEnv["HALO_DEV_PASSWORD"]), deviceDisplayName: "contract"),
            on: details)
        return session
    }

    @Test("the homeserver previews a page it can reach (authenticated media endpoint, title read from the OpenGraph answer)", .timeLimit(.minutes(3)))
    func previewOfALocalPage() async throws {
        let port = MatrixLinkPreviewPort(session: try await signIn())
        let page = try #require(URL(string: "http://127.0.0.1:8008/_matrix/static/"))
        let preview = try #require(try await port.preview(for: page))
        #expect(preview.url == page)
        #expect(preview.title == "Synapse is running")
        // Not tested here: a page that answers 404. The server turns it into a 502, which the SDK retries with a back-off of a minute
        // or more, so the call can take minutes to fail (the app shows nothing meanwhile and the coordinator shares the one request).
    }

    @Test("a server address the homeserver may not fetch (private network) is refused or empty, so no card")
    func blockedAddress() async throws {
        let port = MatrixLinkPreviewPort(session: try await signIn())
        let blocked = try #require(URL(string: "http://10.255.255.1/secret"))
        do {
            let result = try await port.preview(for: blocked)
            #expect(result == nil)
        } catch {
            // refused: fine
        }
    }
}
