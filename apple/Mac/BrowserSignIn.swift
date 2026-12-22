import AppKit
import NookKit

/// Runs the OAuth authorize step in the default browser. Access ends it by redirecting to
/// `nook://oauth/callback`, which macOS hands back to the app as a `GetURL` Apple Event.
@MainActor
final class BrowserSignIn {
    static let shared = BrowserSignIn()
    static let timeout: Duration = .seconds(300)

    private var waiting: CheckedContinuation<URL, Error>?

    /// Opens `url` and waits for the redirect. A new sign-in replaces one left unfinished in the browser.
    func authenticate(_ url: URL) async throws -> URL {
        waiting?.resume(throwing: CancellationError())
        waiting = nil
        let timer = Task { [weak self] in
            try? await Task.sleep(for: Self.timeout)
            self?.finish(.failure(OAuthError.denied("Sign-in timed out. Try again.")))
        }
        defer { timer.cancel() }
        return try await withCheckedThrowingContinuation { continuation in
            waiting = continuation
            if !NSWorkspace.shared.open(url) {
                finish(.failure(OAuthError.denied("Couldn't open the browser.")))
            }
        }
    }

    /// Stops waiting for a sign-in left in the browser.
    func cancel() { finish(.failure(CancellationError())) }

    /// Takes the OAuth redirect; returns false for any other `nook://` URL.
    func handle(_ url: URL) -> Bool {
        guard url.absoluteString.hasPrefix(OAuthClient.redirectURI) else { return false }
        finish(.success(url))
        NSApp.activate()
        return true
    }

    private func finish(_ result: Result<URL, Error>) {
        waiting?.resume(with: result)
        waiting = nil
    }
}
