import Foundation

public struct Changes: Codable, Sendable {
    public var items: [Item]
    public var blocks: [Block]
    public var links: [MentionLink]
    public var cursor: String?
}

public enum APIError: Error, Equatable {
    case unauthorized
    case conflict(Data)
    case http(Int, String)
    case offline
}

/// REST client for docs/api.md.
public struct APIClient: Sendable {
    public var baseURL: URL
    /// Cloudflare Access service token (`nook-apps`).
    public var clientId: String
    public var clientSecret: String
    public var session: URLSession

    public init(baseURL: URL, clientId: String, clientSecret: String, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.clientId = clientId
        self.clientSecret = clientSecret
        self.session = session
    }

    public func changes(since cursor: String?) async throws -> Changes {
        var comps = URLComponents(url: url("/v1/changes"), resolvingAgainstBaseURL: false)!
        if let cursor { comps.queryItems = [URLQueryItem(name: "since", value: cursor)] }
        return try await send(URLRequest(url: comps.url!), as: Changes.self)
    }

    public func put(_ item: Item) async throws -> Item {
        try await send(request("PUT", "/v1/items/\(item.id)", body: item), as: Item.self)
    }

    public func put(_ block: Block) async throws -> Block {
        try await send(request("PUT", "/v1/blocks/\(block.id)", body: block), as: Block.self)
    }

    public func answer(_ id: String, body: AnswerBody) async throws -> Item {
        try await send(request("POST", "/v1/questions/\(id)/answer", body: body), as: Item.self)
    }

    func url(_ path: String) -> URL { baseURL.appending(path: path) }

    func request(_ method: String, _ path: String, body: some Encodable) throws -> URLRequest {
        var r = URLRequest(url: url(path))
        r.httpMethod = method
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONEncoder().encode(body)
        return r
    }

    func send<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        var request = request
        request.setValue(clientId, forHTTPHeaderField: "CF-Access-Client-Id")
        request.setValue(clientSecret, forHTTPHeaderField: "CF-Access-Client-Secret")
        request.timeoutInterval = 30
        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is URLError {
            throw APIError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200..<300: return try JSONDecoder().decode(T.self, from: data)
        case 401, 403: throw APIError.unauthorized
        case 409: throw APIError.conflict(data)
        default: throw APIError.http(status, String(decoding: data, as: UTF8.self))
        }
    }
}

/// Decodes the stored row from a 409 body: the row itself, or wrapped under a key.
func decodeConflict<T: Decodable>(_ data: Data, as type: T.Type) -> T? {
    if let row = try? JSONDecoder().decode(T.self, from: data) { return row }
    if let obj = try? JSONDecoder().decode([String: JSONValue].self, from: data) {
        for key in ["item", "block", "stored", "current", "row"] {
            if let v = obj[key], let d = try? JSONEncoder().encode(v), let row = try? JSONDecoder().decode(T.self, from: d) { return row }
        }
    }
    return nil
}
