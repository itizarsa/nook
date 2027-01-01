import CryptoKit
import Foundation

// Cloudflare Access managed OAuth, as a native public client (docs/api.md, "Managed OAuth").

public enum OAuthError: Error, Equatable {
    case discovery(String)
    case registration(String)
    case token(String)
    case stateMismatch
    case denied(String)
    /// No login, or the refresh token no longer works: the app shows signed out.
    case signedOut
}

/// PKCE (RFC 7636), S256 only.
public struct PKCE: Sendable {
    public let verifier: String
    public let challenge: String

    public init(verifier: String = randomURLSafe(bytes: 32)) {
        self.verifier = verifier
        challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
    }
}

public func randomURLSafe(bytes n: Int) -> String {
    var rng = SystemRandomNumberGenerator()
    return Data((0..<n).map { _ in UInt8.random(in: .min ... .max, using: &rng) }).base64URL
}

extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    init?(base64URL s: String) {
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        b += String(repeating: "=", count: (4 - b.count % 4) % 4)
        self.init(base64Encoded: b)
    }
}

/// Authorization server metadata (RFC 8414), the fields Nook uses.
public struct AuthServer: Codable, Equatable, Sendable {
    public var authorizationEndpoint: URL
    public var tokenEndpoint: URL
    public var registrationEndpoint: URL?
    public var revocationEndpoint: URL?

    enum CodingKeys: String, CodingKey {
        case authorizationEndpoint = "authorization_endpoint"
        case tokenEndpoint = "token_endpoint"
        case registrationEndpoint = "registration_endpoint"
        case revocationEndpoint = "revocation_endpoint"
    }
}

/// The dynamically registered client, kept across sign-outs.
public struct OAuthRegistration: Codable, Equatable, Sendable {
    public var server: String
    public var clientId: String
    public var redirectURI: String
    public var endpoints: AuthServer
    /// `OAuthClient.metadataVersion` at registration; nil for clients registered before it existed.
    public var metadataVersion: Int?
}

public struct OAuthTokens: Codable, Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date
    public var email: String?

    public init(accessToken: String, refreshToken: String?, expiresAt: Date, email: String? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.email = email
    }
}

/// One sign-in in flight: open `authorizeURL`, then pass the callback to `completeSignIn`.
public struct PendingSignIn: Sendable {
    public var authorizeURL: URL
    public var redirectURI: String
    public var verifier: String
    public var state: String
    public var registration: OAuthRegistration
}

public enum OAuthDiscovery {
    /// `resource_metadata="<url>"` from a `WWW-Authenticate` header.
    public static func resourceMetadataURL(_ header: String) -> URL? {
        guard let r = header.range(of: #"resource_metadata="([^"]+)""#, options: .regularExpression) else { return nil }
        let value = header[r].dropFirst("resource_metadata=\"".count).dropLast()
        return URL(string: String(value))
    }

    /// 401 from the API → protected-resource metadata → authorization-server metadata.
    public static func discover(server: URL, session: URLSession) async throws -> AuthServer {
        let (_, response) = try await session.data(from: server.appending(path: "/v1/changes"))
        guard let http = response as? HTTPURLResponse, http.statusCode == 401,
              let header = http.value(forHTTPHeaderField: "WWW-Authenticate"),
              let prmURL = resourceMetadataURL(header) else {
            throw OAuthError.discovery("The server didn't point at OAuth metadata.")
        }
        struct ProtectedResource: Decodable { var authorization_servers: [String] }
        let prm: ProtectedResource = try await getJSON(prmURL, session: session)
        guard let issuer = prm.authorization_servers.first.flatMap(URL.init(string:)),
              var comps = URLComponents(url: issuer, resolvingAgainstBaseURL: false) else {
            throw OAuthError.discovery("No authorization server.")
        }
        // RFC 8414 §3: the well-known segment goes between the host and the issuer's path.
        let path = comps.path.hasSuffix("/") ? String(comps.path.dropLast()) : comps.path
        comps.path = "/.well-known/oauth-authorization-server" + path
        return try await getJSON(comps.url!, session: session)
    }

    static func getJSON<T: Decodable>(_ url: URL, session: URLSession) async throws -> T {
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let value = try? JSONDecoder().decode(T.self, from: data) else {
            throw OAuthError.discovery("Bad metadata at \(url.absoluteString).")
        }
        return value
    }
}

/// The OAuth login for one server: registration, sign-in, refresh, sign-out. Tokens live in `store`.
public actor OAuthClient {
    public static let tokensAccount = "nook-oauth-tokens"
    public static let clientAccount = "nook-oauth-client"
    /// Where the server's `/oauth/callback` bounces the code: this scheme ends the iPhone's web sheet and
    /// reopens the Mac app.
    public static let appCallback = "nook://oauth/callback"
    public static let callbackScheme = "nook"
    /// RFC 7591 client metadata, shown on the Access consent page. Access keeps these three; it drops `software_*`.
    static let clientMetadata: [String: String] = [
        "client_name": "Nook",
        "client_uri": "https://github.com/itizarsa/nook",
        "logo_uri": "https://raw.githubusercontent.com/itizarsa/nook/main/apple/Design/AppIcon-256.png",
    ]
    /// Bump when `clientMetadata` changes: installs register again on their next sign-in to pick it up.
    public static let metadataVersion = 2
    /// Refresh this long before the access token runs out.
    static let leeway: TimeInterval = 60

    public nonisolated let server: URL
    nonisolated let store: any SecretStore
    let session: URLSession
    let now: @Sendable () -> Date
    var refreshing: Task<OAuthTokens, Error>?

    public init(server: URL, store: any SecretStore, session: URLSession = .shared, now: @escaping @Sendable () -> Date = { Date() }) {
        self.server = server
        self.store = store
        self.session = session
        self.now = now
    }

    // MARK: Stored state

    public nonisolated var tokens: OAuthTokens? { decode(store.load(Self.tokensAccount)) }

    /// The redirect URI the apps register and sign in with: an https page on the server (listed in the
    /// Access app's allowed URIs), so the consent page names the app instead of showing "null".
    public nonisolated var redirectURI: String { server.appending(path: "oauth/callback").absoluteString }

    /// The stored client for this server, whatever it was registered with: refresh and revoke keep
    /// working for a login made with an older redirect URI or metadata.
    nonisolated var storedRegistration: OAuthRegistration? {
        let reg: OAuthRegistration? = decode(store.load(Self.clientAccount))
        return reg?.server == server.absoluteString ? reg : nil
    }

    /// The stored client, if it was registered for this server, the current redirect URI and metadata.
    /// Anything older doesn't match, so the next sign-in registers again.
    public nonisolated var registration: OAuthRegistration? {
        guard let reg = storedRegistration, reg.redirectURI == redirectURI,
              reg.metadataVersion == Self.metadataVersion else { return nil }
        return reg
    }

    nonisolated func storeTokens(_ t: OAuthTokens?) { store.save(Self.tokensAccount, t.flatMap(encode)) }

    // MARK: Sign-in

    /// Discovers, registers once, and builds the authorize URL.
    public func prepareSignIn() async throws -> PendingSignIn {
        let reg = try await registered()
        let redirectURI = reg.redirectURI
        let pkce = PKCE()
        let state = randomURLSafe(bytes: 16)
        var url = URLComponents(url: reg.endpoints.authorizationEndpoint, resolvingAgainstBaseURL: false)!
        url.queryItems = [
            .init(name: "response_type", value: "code"),
            .init(name: "client_id", value: reg.clientId),
            .init(name: "redirect_uri", value: redirectURI),
            .init(name: "code_challenge", value: pkce.challenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: state),
            .init(name: "resource", value: server.absoluteString),
        ]
        return PendingSignIn(authorizeURL: url.url!, redirectURI: redirectURI, verifier: pkce.verifier, state: state, registration: reg)
    }

    /// Exchanges the code from the redirect for tokens and stores them.
    @discardableResult
    public func completeSignIn(_ pending: PendingSignIn, callback: URL) async throws -> OAuthTokens {
        let query = Dictionary(URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems?.map { ($0.name, $0.value ?? "") } ?? [], uniquingKeysWith: { a, _ in a })
        if let error = query["error"] { throw OAuthError.denied(query["error_description"] ?? error) }
        guard query["state"] == pending.state else { throw OAuthError.stateMismatch }
        guard let code = query["code"] else { throw OAuthError.token("No code in the redirect.") }
        let (status, data) = try await postForm(pending.registration.endpoints.tokenEndpoint, [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": pending.redirectURI,
            "client_id": pending.registration.clientId,
            "code_verifier": pending.verifier,
        ])
        guard status == 200, let t = parseTokens(data, previous: nil) else {
            throw OAuthError.token(String(decoding: data, as: UTF8.self))
        }
        storeTokens(t)
        return t
    }

    func registered() async throws -> OAuthRegistration {
        if let reg = registration { return reg }
        let endpoints = try await OAuthDiscovery.discover(server: server, session: session)
        guard let endpoint = endpoints.registrationEndpoint else { throw OAuthError.registration("No registration endpoint.") }
        var r = URLRequest(url: endpoint)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: (Self.clientMetadata as [String: Any]).merging([
            "redirect_uris": [redirectURI],
            "grant_types": ["authorization_code", "refresh_token"],
            "response_types": ["code"],
            "token_endpoint_auth_method": "none",
        ]) { a, _ in a })
        let (data, response) = try await session.data(for: r)
        struct Registered: Decodable { var client_id: String }
        guard (200..<300).contains((response as? HTTPURLResponse)?.statusCode ?? 0),
              let out = try? JSONDecoder().decode(Registered.self, from: data) else {
            throw OAuthError.registration(String(decoding: data, as: UTF8.self))
        }
        let reg = OAuthRegistration(server: server.absoluteString, clientId: out.client_id, redirectURI: redirectURI,
                                    endpoints: endpoints, metadataVersion: Self.metadataVersion)
        store.save(Self.clientAccount, encode(reg))
        return reg
    }

    // MARK: Tokens

    /// A current access token, refreshed first when it's about to run out.
    public func accessToken() async throws -> String {
        guard let t = tokens else { throw OAuthError.signedOut }
        if t.expiresAt.timeIntervalSince(now()) > Self.leeway { return t.accessToken }
        return try await refresh().accessToken
    }

    /// Refreshes now (also after a 401). A rejected refresh token signs out.
    @discardableResult
    public func refresh() async throws -> OAuthTokens {
        if let refreshing { return try await refreshing.value }
        let task = Task { try await self.performRefresh() }
        refreshing = task
        defer { refreshing = nil }
        return try await task.value
    }

    func performRefresh() async throws -> OAuthTokens {
        guard let t = tokens, let refreshToken = t.refreshToken, let reg = storedRegistration else {
            storeTokens(nil)
            throw OAuthError.signedOut
        }
        let status: Int, data: Data
        do {
            (status, data) = try await postForm(reg.endpoints.tokenEndpoint, [
                "grant_type": "refresh_token",
                "refresh_token": refreshToken,
                "client_id": reg.clientId,
            ])
        } catch is URLError {
            throw APIError.offline
        }
        if (400..<500).contains(status) {
            storeTokens(nil)
            throw OAuthError.signedOut
        }
        guard status == 200, let fresh = parseTokens(data, previous: t) else {
            throw OAuthError.token(String(decoding: data, as: UTF8.self))
        }
        storeTokens(fresh)
        return fresh
    }

    /// Forgets the tokens (the registration stays). Returns them for `revoke`.
    @discardableResult
    public nonisolated func signOut() -> OAuthTokens? {
        let old = tokens
        storeTokens(nil)
        return old
    }

    /// Best-effort revocation of a signed-out login.
    public func revoke(_ t: OAuthTokens) async {
        guard let reg = storedRegistration, let endpoint = reg.endpoints.revocationEndpoint else { return }
        let token = t.refreshToken ?? t.accessToken
        _ = try? await postForm(endpoint, [
            "token": token,
            "token_type_hint": t.refreshToken == nil ? "access_token" : "refresh_token",
            "client_id": reg.clientId,
        ])
    }

    // MARK: Helpers

    func parseTokens(_ data: Data, previous: OAuthTokens?) -> OAuthTokens? {
        struct Response: Decodable {
            var access_token: String
            var refresh_token: String?
            var expires_in: Double?
            var id_token: String?
        }
        guard let r = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        let email = r.id_token.flatMap(jwtEmail) ?? jwtEmail(r.access_token) ?? previous?.email
        return OAuthTokens(accessToken: r.access_token, refreshToken: r.refresh_token ?? previous?.refreshToken,
                           expiresAt: now().addingTimeInterval(r.expires_in ?? 900), email: email)
    }

    func postForm(_ url: URL, _ fields: [String: String]) async throws -> (Int, Data) {
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.httpBody = Data(formEncode(fields).utf8)
        r.timeoutInterval = 30
        let (data, response) = try await session.data(for: r)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    }
}

func formEncode(_ fields: [String: String]) -> String {
    var allowed = CharacterSet.alphanumerics
    allowed.insert(charactersIn: "-._~")
    return fields.sorted { $0.key < $1.key }
        .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
        .joined(separator: "&")
}

/// The `email` claim of a JWT, if the token is one.
func jwtEmail(_ jwt: String) -> String? {
    let parts = jwt.split(separator: ".")
    guard parts.count == 3, let data = Data(base64URL: String(parts[1])),
          let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
    return claims["email"] as? String
}

private func decode<T: Decodable>(_ s: String?) -> T? {
    s.flatMap { try? JSONDecoder().decode(T.self, from: Data($0.utf8)) }
}

private func encode<T: Encodable>(_ value: T) -> String? {
    (try? JSONEncoder().encode(value)).map { String(decoding: $0, as: UTF8.self) }
}
