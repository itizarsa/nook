import Foundation
@testable import NookKit

/// An in-process fake of the Worker behind a URLProtocol: LWW on updatedAt, 409 with the stored row.
final class StubServer: @unchecked Sendable {
    struct Request { var method: String; var path: String; var query: String?; var body: Data?; var mime: String? = nil }

    private let lock = NSLock()
    var items: [String: Item] = [:]
    var links: [MentionLink] = []
    var blocks: [String: Block] = [:]
    var version = 0
    var changedAt: [String: Int] = [:]
    var requests: [Request] = []
    var media: [String: (mime: String, data: Data)] = [:]
    var offline = false

    /// Servers by id; each session sends its server's id, so suites running in parallel don't share one.
    nonisolated(unsafe) static var servers: [String: StubServer] = [:]
    static let registry = NSLock()
    let id = newID()

    func withLock<T>(_ f: () throws -> T) rethrows -> T { lock.lock(); defer { lock.unlock() }; return try f() }

    func seed(_ item: Item) { withLock { version += 1; items[item.id] = item; changedAt[item.id] = version } }

    func session() -> URLSession {
        StubServer.registry.withLock { StubServer.servers[id] = self }
        let config = URLSessionConfiguration.ephemeral
        config.httpAdditionalHeaders = ["X-Stub-Server": id]
        config.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: config)
    }

    func handle(_ req: Request) -> (Int, Data) {
        withLock {
            requests.append(req)
            let enc = JSONEncoder()
            let parts = req.path.split(separator: "/").map(String.init) // v1, items, id
            switch (req.method, parts.count > 1 ? parts[1] : "") {
            case ("GET", "changes"):
                let since = req.query.flatMap { q in q.split(separator: "=").last.map { Int($0) ?? 0 } } ?? 0
                let changedItems = items.values.filter { (changedAt[$0.id] ?? 0) > since }
                let changedBlocks = blocks.values.filter { (changedAt[$0.id] ?? 0) > since }
                let body = Changes(items: Array(changedItems), blocks: Array(changedBlocks),
                                   links: links.filter { l in changedItems.contains { $0.id == l.fromId } }, cursor: String(version))
                return (200, try! enc.encode(body))
            case ("PUT", "items"):
                let item = try! JSONDecoder().decode(Item.self, from: req.body!)
                if let stored = items[item.id], stored.updatedAt > item.updatedAt { return (409, try! enc.encode(stored)) }
                version += 1; items[item.id] = item; changedAt[item.id] = version
                return (200, try! enc.encode(item))
            case ("POST", "media"):
                let key = newID(), data = req.body ?? Data()
                media[key] = (req.mime ?? "", data)
                return (200, try! enc.encode(UploadedMedia(mediaKey: key, bytes: data.count, mime: req.mime ?? "")))
            case ("PUT", "blocks"):
                let block = try! JSONDecoder().decode(Block.self, from: req.body!)
                if let stored = blocks[block.id], stored.updatedAt > block.updatedAt { return (409, try! enc.encode(stored)) }
                version += 1; blocks[block.id] = block; changedAt[block.id] = version
                return (200, try! enc.encode(block))
            default:
                return (404, Data(#"{"error":"not_found"}"#.utf8))
            }
        }
    }
}

final class StubProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let id = request.value(forHTTPHeaderField: "X-Stub-Server") ?? ""
        guard let server = StubServer.registry.withLock({ StubServer.servers[id] }) else { return }
        if server.offline {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let body = requestBody(request)
        let url = request.url!
        let authorized = request.value(forHTTPHeaderField: "CF-Access-Client-Id") == "test-client.access"
            && request.value(forHTTPHeaderField: "CF-Access-Client-Secret") == "test-secret"
        let (status, data): (Int, Data) = authorized
            ? server.handle(.init(method: request.httpMethod ?? "GET", path: url.path(), query: url.query(), body: body,
                                mime: request.value(forHTTPHeaderField: "Content-Type")))
            : (401, Data(#"{"error":"unauthorized"}"#.utf8))
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// URLProtocol sees uploads as a stream, not `httpBody`.
func requestBody(_ request: URLRequest) -> Data? {
    if let body = request.httpBody { return body }
    guard let stream = request.httpBodyStream else { return nil }
    stream.open(); defer { stream.close() }
    var data = Data(); var buf = [UInt8](repeating: 0, count: 4096)
    while stream.hasBytesAvailable { let n = stream.read(&buf, maxLength: buf.count); if n <= 0 { break }; data.append(buf, count: n) }
    return data
}
