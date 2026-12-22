import Foundation
import Security

public protocol TokenStore: Sendable {
    func load() -> String?
    func save(_ token: String?)
}

/// The Access service token's client secret in the Keychain (generic password).
public struct KeychainTokenStore: TokenStore {
    let service: String
    let account = "nook-access-client-secret"

    public init(service: String = "app.nook.sync") { self.service = service }

    var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    public func load() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func save(_ token: String?) {
        SecItemDelete(query as CFDictionary)
        guard let token, !token.isEmpty else { return }
        var q = query
        q[kSecValueData as String] = Data(token.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Server URL and Access client id (UserDefaults), Access client secret (Keychain). Sync is off while any is unset.
public struct SyncSettings: Sendable {
    public static let urlKey = "nook.serverURL"
    public static let clientIdKey = "nook.accessClientId"
    let tokens: any TokenStore

    public init(tokens: any TokenStore = KeychainTokenStore()) { self.tokens = tokens }

    public var serverURL: URL? {
        get { UserDefaults.standard.string(forKey: Self.urlKey).flatMap(URL.init(string:)) }
        nonmutating set { UserDefaults.standard.set(newValue?.absoluteString, forKey: Self.urlKey) }
    }

    public var clientId: String? {
        get { UserDefaults.standard.string(forKey: Self.clientIdKey) }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: Self.clientIdKey) }
    }

    public var clientSecret: String? {
        get { tokens.load() }
        nonmutating set { tokens.save(newValue) }
    }

    /// A client when all are set, else nil (sync off).
    public func client(session: URLSession = .shared) -> APIClient? {
        guard let url = serverURL, let clientId, !clientId.isEmpty, let clientSecret, !clientSecret.isEmpty else { return nil }
        return APIClient(baseURL: url, clientId: clientId, clientSecret: clientSecret, session: session)
    }
}
