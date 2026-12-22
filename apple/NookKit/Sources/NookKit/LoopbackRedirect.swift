import Foundation
import Network

/// The OAuth redirect target: a one-sign-in HTTP listener on an ephemeral 127.0.0.1 port.
/// Access only allows loopback redirect URIs, and `ASWebAuthenticationSession` only finishes on a custom
/// scheme, so `/callback?<query>` answers with a 302 to `nook://oauth/callback?<query>`, which closes the sheet.
public final class LoopbackRedirect: @unchecked Sendable {
    public static let callbackScheme = "nook"
    let listener: NWListener
    let queue = DispatchQueue(label: "nook.oauth.loopback")
    var started: CheckedContinuation<UInt16, Error>?

    public init() throws {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: params)
    }

    /// Starts listening and returns the port.
    public func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { cont in
            queue.async { [self] in
                started = cont
                listener.stateUpdateHandler = { [weak self] state in self?.listenerChanged(state) }
                listener.newConnectionHandler = { [weak self] c in self?.serve(c) }
                listener.start(queue: queue)
            }
        }
    }

    public func stop() { listener.cancel() }

    func listenerChanged(_ state: NWListener.State) {
        switch state {
        case .ready:
            started?.resume(returning: listener.port?.rawValue ?? 0)
            started = nil
        case .failed(let error):
            started?.resume(throwing: error)
            started = nil
        default:
            break
        }
    }

    func serve(_ c: NWConnection) {
        c.start(queue: queue)
        c.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { data, _, _, _ in
            let line = data.map { String(decoding: $0, as: UTF8.self) }?.components(separatedBy: "\r\n").first ?? ""
            let target = line.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
            let parts = target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            let response = parts.first == "/callback"
                ? "HTTP/1.1 302 Found\r\nLocation: \(Self.callbackScheme)://oauth/callback?\(parts.count > 1 ? parts[1] : "")\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                : "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            c.send(content: Data(response.utf8), completion: .contentProcessed { _ in c.cancel() })
        }
    }
}
