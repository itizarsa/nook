import Foundation
import Security

public protocol TokenStore: Sendable {
    func load() -> String?
    func save(_ token: String?)
}

/// The bearer token in the Keychain (generic password).
public struct KeychainTokenStore: TokenStore {
    let service: String
    let account = "nook-token"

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

/// Server URL (UserDefaults) and token (Keychain). Sync is off while either is unset.
public struct SyncSettings: Sendable {
    public static let urlKey = "nook.serverURL"
    let tokens: any TokenStore

    public init(tokens: any TokenStore = KeychainTokenStore()) { self.tokens = tokens }

    public var serverURL: URL? {
        get { UserDefaults.standard.string(forKey: Self.urlKey).flatMap(URL.init(string:)) }
        nonmutating set { UserDefaults.standard.set(newValue?.absoluteString, forKey: Self.urlKey) }
    }

    public var token: String? {
        get { tokens.load() }
        nonmutating set { tokens.save(newValue) }
    }

    /// A client when both are set, else nil (sync off).
    public func client(session: URLSession = .shared) -> APIClient? {
        guard let url = serverURL, let token, !token.isEmpty else { return nil }
        return APIClient(baseURL: url, token: token, session: session)
    }
}
