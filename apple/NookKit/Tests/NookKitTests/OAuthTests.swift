import Foundation
import Testing
@testable import NookKit

/// A fake of Access managed OAuth plus `/v1/changes`, behind a URLProtocol.
final class OAuthStub: @unchecked Sendable {
    struct Seen { var method: String; var url: URL; var headers: [String: String]; var body: String }
    typealias Reply = (status: Int, headers: [String: String], body: String)

    private let lock = NSLock()
    private(set) var seen: [Seen] = []
    var refreshStatus = 200
    var nextAccess = "new-access"
    /// The bearer token `/v1/changes` accepts.
    var validAccess = "new-access"
    nonisolated(unsafe) static var current: OAuthStub?

    func session() -> URLSession {
        OAuthStub.current = self
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [OAuthStubProtocol.self]
        return URLSession(configuration: config)
    }

    func requests(_ path: String) -> [Seen] { lock.withLock { seen.filter { $0.url.path() == path } } }

    func handle(_ r: Seen) -> Reply {
        lock.withLock { seen.append(r) }
        switch (r.method, r.url.host() ?? "", r.url.path()) {
        case ("GET", "nook.test", "/v1/changes"):
            if r.headers["Authorization"] == "Bearer \(validAccess)" || r.headers["CF-Access-Client-Id"] == "svc-id" {
                return (200, [:], #"{"items":[],"blocks":[],"links":[],"cursor":"0"}"#)
            }
            return (401, ["WWW-Authenticate": #"Bearer realm="OAuth", error="invalid_token", resource_metadata="https://nook.test/.well-known/cloudflare-access-protected-resource/v1/changes""#],
                    #"{"error":"invalid_token"}"#)
        case ("GET", "nook.test", "/.well-known/cloudflare-access-protected-resource/v1/changes"):
            return (200, [:], #"{"resource":"https://nook.test/v1/changes","authorization_servers":["https://team.test"]}"#)
        case ("GET", "team.test", "/.well-known/oauth-authorization-server"):
            return (200, [:], """
            {"issuer":"https://team.test","authorization_endpoint":"https://team.test/authorize","token_endpoint":"https://team.test/token",
             "registration_endpoint":"https://team.test/register","revocation_endpoint":"https://team.test/revoke","code_challenge_methods_supported":["S256"]}
            """)
        case ("POST", "team.test", "/register"):
            return (201, [:], #"{"client_id":"client-123","redirect_uris":["https://nook.test/oauth/callback"]}"#)
        case ("POST", "team.test", "/token"):
            let form = formFields(r.body)
            if form["grant_type"] == "refresh_token", refreshStatus != 200 { return (refreshStatus, [:], #"{"error":"invalid_grant"}"#) }
            return (200, [:], #"{"access_token":"\#(nextAccess)","token_type":"Bearer","expires_in":900,"refresh_token":"refresh-2"}"#)
        case ("POST", "team.test", "/revoke"):
            return (200, [:], "")
        default:
            return (404, [:], "")
        }
    }
}

final class OAuthStubProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let stub = OAuthStub.current!
        let url = request.url!
        let reply = stub.handle(.init(method: request.httpMethod ?? "GET", url: url, headers: request.allHTTPHeaderFields ?? [:],
                                      body: String(decoding: requestBody(request) ?? Data(), as: UTF8.self)))
        var headers = reply.headers
        headers["Content-Type"] = "application/json"
        let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

func formFields(_ body: String) -> [String: String] {
    Dictionary(body.split(separator: "&").map { pair in
        let kv = pair.split(separator: "=", maxSplits: 1).map { String($0).removingPercentEncoding ?? String($0) }
        return (kv[0], kv.count > 1 ? kv[1] : "")
    }, uniquingKeysWith: { a, _ in a })
}

func query(_ url: URL) -> [String: String] {
    Dictionary(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.map { ($0.name, $0.value ?? "") } ?? [], uniquingKeysWith: { a, _ in a })
}

/// A JWT-shaped token whose payload carries `email` (unsigned; the client only reads claims).
func fakeJWT(email: String) -> String {
    let payload = Data(#"{"email":"\#(email)","type":"app"}"#.utf8).base64URL
    return "eyJhbGciOiJub25lIn0.\(payload).sig"
}

@Suite(.serialized)
struct OAuthTests {
    let stub = OAuthStub()
    let store = MemoryStore()
    let server = URL(string: "https://nook.test")!
    let clock = Clock()

    final class Clock: @unchecked Sendable { var now = Date(timeIntervalSince1970: 1_000_000) }

    func client() -> OAuthClient {
        let clock = clock
        return OAuthClient(server: server, store: store, session: stub.session(), now: { clock.now })
    }

    func signedIn(_ oauth: OAuthClient, access: String = "old-access", expiresIn: TimeInterval = 900) async throws {
        _ = try await oauth.prepareSignIn() // registers
        oauth.storeTokens(OAuthTokens(accessToken: access, refreshToken: "refresh-1", expiresAt: clock.now.addingTimeInterval(expiresIn)))
    }

    @Test func pkceMatchesTheRFC7636Example() {
        let pkce = PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        #expect(pkce.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        let random = PKCE()
        #expect(random.verifier.count == 43)
        #expect(random.verifier.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
        #expect(PKCE().verifier != random.verifier)
    }

    @Test func discoveryFollowsThe401() async throws {
        let header = #"Bearer realm="OAuth", error="invalid_token", resource_metadata="https://x.test/.well-known/a/b""#
        #expect(OAuthDiscovery.resourceMetadataURL(header)?.absoluteString == "https://x.test/.well-known/a/b")

        let auth = try await OAuthDiscovery.discover(server: server, session: stub.session())
        #expect(auth.authorizationEndpoint.absoluteString == "https://team.test/authorize")
        #expect(auth.tokenEndpoint.absoluteString == "https://team.test/token")
        #expect(auth.registrationEndpoint?.absoluteString == "https://team.test/register")
        #expect(stub.seen.map(\.url.path) == ["/v1/changes", "/.well-known/cloudflare-access-protected-resource/v1/changes", "/.well-known/oauth-authorization-server"])
    }

    @Test func registersOnceAndBuildsTheAuthorizeURL() async throws {
        let oauth = client()
        let first = try await oauth.prepareSignIn()
        let second = try await oauth.prepareSignIn()

        let registrations = stub.requests("/register")
        #expect(registrations.count == 1)
        let body = try JSONSerialization.jsonObject(with: Data(registrations[0].body.utf8)) as? [String: Any]
        #expect(body?["redirect_uris"] as? [String] == ["https://nook.test/oauth/callback"])
        #expect(body?["token_endpoint_auth_method"] as? String == "none")
        #expect(body?["grant_types"] as? [String] == ["authorization_code", "refresh_token"])
        #expect(body?["client_name"] as? String == "Nook")
        #expect(body?["client_uri"] as? String == "https://github.com/itizarsa/nook")
        #expect(body?["logo_uri"] as? String == "https://raw.githubusercontent.com/itizarsa/nook/main/apple/Design/AppIcon-256.png")
        #expect(oauth.registration?.metadataVersion == OAuthClient.metadataVersion)
        #expect(oauth.registration?.clientId == "client-123")

        let q = query(first.authorizeURL)
        #expect(first.authorizeURL.absoluteString.hasPrefix("https://team.test/authorize?"))
        #expect(q["response_type"] == "code")
        #expect(q["client_id"] == "client-123")
        #expect(q["redirect_uri"] == "https://nook.test/oauth/callback")
        #expect(q["code_challenge"] == PKCE(verifier: first.verifier).challenge)
        #expect(q["code_challenge_method"] == "S256")
        #expect(q["state"] == first.state)
        #expect(q["resource"] == "https://nook.test")
        #expect(second.state != first.state)
        #expect(second.verifier != first.verifier)
    }

    @Test func exchangesTheCodeAndStoresTokens() async throws {
        stub.nextAccess = fakeJWT(email: "owner@example.com")
        let oauth = client()
        let pending = try await oauth.prepareSignIn()

        await #expect(throws: OAuthError.stateMismatch) {
            try await oauth.completeSignIn(pending, callback: URL(string: "nook://oauth/callback?code=abc&state=wrong")!)
        }
        let tokens = try await oauth.completeSignIn(pending, callback: URL(string: "nook://oauth/callback?code=abc&state=\(pending.state)")!)

        let form = formFields(try #require(stub.requests("/token").last).body)
        #expect(form == ["grant_type": "authorization_code", "code": "abc", "redirect_uri": "https://nook.test/oauth/callback",
                         "client_id": "client-123", "code_verifier": pending.verifier])
        #expect(tokens.email == "owner@example.com")
        #expect(tokens.refreshToken == "refresh-2")
        #expect(tokens.expiresAt == clock.now.addingTimeInterval(900))
        #expect(oauth.tokens == tokens)
    }

    @Test func refreshesOnlyNearExpiry() async throws {
        let oauth = client()
        try await signedIn(oauth, expiresIn: 600)
        #expect(try await oauth.accessToken() == "old-access")
        #expect(stub.requests("/token").isEmpty)

        clock.now = clock.now.addingTimeInterval(570) // 30 s left
        #expect(try await oauth.accessToken() == "new-access")
        let form = formFields(try #require(stub.requests("/token").last).body)
        #expect(form == ["grant_type": "refresh_token", "refresh_token": "refresh-1", "client_id": "client-123"])
        #expect(oauth.tokens?.refreshToken == "refresh-2")
    }

    @Test func rejectedRefreshSignsOut() async throws {
        stub.refreshStatus = 400
        let oauth = client()
        try await signedIn(oauth, expiresIn: 10)
        await #expect(throws: OAuthError.signedOut) { try await oauth.accessToken() }
        #expect(oauth.tokens == nil)
        #expect(oauth.registration != nil)
    }

    @Test func apiClientRefreshesOnceOn401() async throws {
        let oauth = client()
        try await signedIn(oauth, access: "revoked-access")
        let api = APIClient(baseURL: server, credentials: .oauth(oauth), session: stub.session())
        _ = try await api.changes(since: nil)
        let calls = stub.seen.filter { $0.url.host() == "nook.test" || $0.url.path() == "/token" }.suffix(3)
        #expect(calls.map(\.url.path) == ["/v1/changes", "/token", "/v1/changes"])
        #expect(calls.first?.headers["Authorization"] == "Bearer revoked-access")
        #expect(calls.last?.headers["Authorization"] == "Bearer new-access")
    }

    @Test func sendsBearerWhenSignedInAndServiceTokenWhenConfigured() async throws {
        let oauth = client()
        try await signedIn(oauth, access: "new-access")
        _ = try await APIClient(baseURL: server, credentials: .oauth(oauth), session: stub.session()).changes(since: nil)
        let bearer = try #require(stub.requests("/v1/changes").last)
        #expect(bearer.headers["Authorization"] == "Bearer new-access")
        #expect(bearer.headers["CF-Access-Client-Id"] == nil)

        _ = try await APIClient(baseURL: server, clientId: "svc-id", clientSecret: "svc-secret", session: stub.session()).changes(since: nil)
        let service = try #require(stub.requests("/v1/changes").last)
        #expect(service.headers["CF-Access-Client-Id"] == "svc-id")
        #expect(service.headers["CF-Access-Client-Secret"] == "svc-secret")
        #expect(service.headers["Authorization"] == nil)
    }

    @Test func signedOutSyncReportsSignedOut() async throws {
        stub.refreshStatus = 401
        let oauth = client()
        try await signedIn(oauth, expiresIn: 0)
        let engine = SyncEngine(db: try AppDatabase.inMemory(), client: APIClient(baseURL: server, credentials: .oauth(oauth), session: stub.session()))
        #expect(await engine.sync() == .signedOut)
    }

    @Test func signOutClearsTheStoredTokens() async throws {
        // A MemoryStore, never KeychainStore: tests must not touch the login keychain.
        let keychain = MemoryStore()
        let oauth = OAuthClient(server: server, store: keychain, session: stub.session())
        _ = try await oauth.prepareSignIn()
        oauth.storeTokens(OAuthTokens(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture, email: "owner@example.com"))
        #expect(oauth.tokens?.email == "owner@example.com")

        let old = oauth.signOut()
        await oauth.revoke(try #require(old))
        #expect(oauth.tokens == nil)
        #expect(keychain.load(OAuthClient.tokensAccount) == nil)
        #expect(oauth.registration?.clientId == "client-123") // registration survives sign-out
        #expect(formFields(try #require(stub.requests("/revoke").last).body)["token"] == "r")
    }

    @Test func reRegistersAClientFromTheLoopbackRedirect() async throws {
        let endpoints = try await OAuthDiscovery.discover(server: server, session: stub.session())
        let old = OAuthRegistration(server: server.absoluteString, clientId: "loopback-client", redirectURI: "http://127.0.0.1/callback", endpoints: endpoints)
        store.save(OAuthClient.clientAccount, String(decoding: try JSONEncoder().encode(old), as: UTF8.self))
        let oauth = client()
        #expect(oauth.registration == nil)

        let pending = try await oauth.prepareSignIn()
        #expect(stub.requests("/register").count == 1)
        #expect(query(pending.authorizeURL)["client_id"] == "client-123")
        #expect(oauth.registration?.redirectURI == "https://nook.test/oauth/callback")
    }

    @Test func aLoginFromTheOldRedirectKeepsRefreshing() async throws {
        let endpoints = try await OAuthDiscovery.discover(server: server, session: stub.session())
        let old = OAuthRegistration(server: server.absoluteString, clientId: "scheme-client", redirectURI: "nook://oauth/callback",
                                    endpoints: endpoints, metadataVersion: OAuthClient.metadataVersion)
        store.save(OAuthClient.clientAccount, String(decoding: try JSONEncoder().encode(old), as: UTF8.self))
        let oauth = client()
        oauth.storeTokens(OAuthTokens(accessToken: "a", refreshToken: "refresh-1", expiresAt: clock.now.addingTimeInterval(10)))

        #expect(try await oauth.accessToken() == "new-access")
        #expect(formFields(try #require(stub.requests("/token").last).body)["client_id"] == "scheme-client")
        #expect(oauth.registration == nil) // the next sign-in registers the https redirect
    }

    @Test func reRegistersAClientWithOlderMetadata() async throws {
        let endpoints = try await OAuthDiscovery.discover(server: server, session: stub.session())
        // Registered before the metadata version existed: no name/logo on the consent page.
        let old = OAuthRegistration(server: server.absoluteString, clientId: "nameless-client", redirectURI: "https://nook.test/oauth/callback", endpoints: endpoints)
        store.save(OAuthClient.clientAccount, String(decoding: try JSONEncoder().encode(old), as: UTF8.self))
        let oauth = client()
        #expect(oauth.registration == nil)

        let pending = try await oauth.prepareSignIn()
        let registrations = stub.requests("/register")
        #expect(registrations.count == 1)
        let body = try JSONSerialization.jsonObject(with: Data(registrations[0].body.utf8)) as? [String: Any]
        #expect(body?["client_uri"] as? String == "https://github.com/itizarsa/nook")
        #expect(query(pending.authorizeURL)["client_id"] == "client-123")
        #expect(oauth.registration?.metadataVersion == OAuthClient.metadataVersion)

        _ = try await oauth.prepareSignIn()
        #expect(stub.requests("/register").count == 1) // current metadata: no second registration
    }
}
