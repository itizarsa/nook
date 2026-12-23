import Foundation
import Security

/// Small secrets by account name: the Keychain in the apps, memory in tests.
public protocol SecretStore: Sendable {
    func load(_ account: String) -> String?
    func save(_ account: String, _ value: String?)
}

/// The app's Keychain store: `security` on the Mac (see `SecurityCLIStore`), `SecItem` on iOS.
public func systemSecretStore() -> any SecretStore {
    #if os(macOS)
    SecurityCLIStore()
    #else
    KeychainStore()
    #endif
}

/// Generic passwords in the Keychain under one service, through `SecItem`. iOS only in the apps: on the Mac
/// every unsigned build is a new identity and would prompt after each upgrade.
public struct KeychainStore: SecretStore {
    let service: String

    public init(service: String = "app.nook.sync") {
        // Tests use MemoryStore: the login keychain asks for the owner's password when a test runner reads it.
        let name = ProcessInfo.processInfo.processName
        precondition(!name.contains("swiftpm-testing-helper") && !name.hasSuffix("xctest") && NSClassFromString("XCTestCase") == nil,
                     "KeychainStore in a test run; use MemoryStore")
        self.service = service
    }

    func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    public func load(_ account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func save(_ account: String, _ value: String?) {
        SecItemDelete(query(account) as CFDictionary)
        guard let value, !value.isEmpty else { return }
        var q = query(account)
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Secrets in memory (tests and `-uitest` launches).
public final class MemoryStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String]

    public init(_ values: [String: String] = [:]) { self.values = values }

    public func load(_ account: String) -> String? { lock.withLock { values[account] } }
    public func save(_ account: String, _ value: String?) { lock.withLock { values[account] = value?.isEmpty == false ? value : nil } }
}

/// Server URL and the Advanced service token. The OAuth login lives in the same secret store (see `OAuthClient`).
public struct SyncSettings: @unchecked Sendable { // UserDefaults is thread-safe
    public static let defaultServer = URL(string: "https://nook.arshath.me")!
    public static let urlKey = "nook.serverURL"
    public static let clientIdKey = "nook.accessClientId"
    static let clientSecretAccount = "nook-access-client-secret"
    public let secrets: any SecretStore
    let defaults: UserDefaults

    /// No default store: a test that forgot one would read the real Keychain item and raise a keychain prompt.
    public init(secrets: any SecretStore, defaults: UserDefaults = .standard) {
        self.secrets = secrets
        self.defaults = defaults
    }

    /// The stored server, else `defaultServer`.
    public var serverURL: URL {
        get { defaults.string(forKey: Self.urlKey).flatMap { $0.isEmpty ? nil : URL(string: $0) } ?? Self.defaultServer }
        nonmutating set {
            defaults.set(newValue == Self.defaultServer ? nil : newValue.absoluteString, forKey: Self.urlKey)
        }
    }

    public var clientId: String? {
        get { defaults.string(forKey: Self.clientIdKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.clientIdKey) }
    }

    public var clientSecret: String? {
        get { secrets.load(Self.clientSecretAccount) }
        nonmutating set { secrets.save(Self.clientSecretAccount, newValue) }
    }

    /// The service token when both halves are set.
    public var serviceToken: Credentials? {
        guard let clientId, !clientId.isEmpty, let clientSecret, !clientSecret.isEmpty else { return nil }
        return .serviceToken(id: clientId, secret: clientSecret)
    }
}
