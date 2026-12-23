import Foundation

public struct Changes: Codable, Sendable {
    public var items: [Item]
    public var blocks: [Block]
    public var links: [MentionLink]
    public var cursor: String?
}

/// The `POST /v1/media` response.
public struct UploadedMedia: Codable, Sendable {
    public var mediaKey: String
    public var bytes: Int
    public var mime: String
}

public enum APIError: Error, Equatable {
    case unauthorized
    case conflict(Data)
    case http(Int, String)
    case offline
}

/// How requests get past Cloudflare Access.
public enum Credentials: Sendable {
    /// The `nook-apps` service token (Advanced).
    case serviceToken(id: String, secret: String)
    /// The Google login, as an OAuth bearer token.
    case oauth(OAuthClient)
}

/// REST client for docs/api.md.
public struct APIClient: Sendable {
    public var baseURL: URL
    public var credentials: Credentials
    public var session: URLSession

    public init(baseURL: URL, credentials: Credentials, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.credentials = credentials
        self.session = session
    }

    public init(baseURL: URL, clientId: String, clientSecret: String, session: URLSession = .shared) {
        self.init(baseURL: baseURL, credentials: .serviceToken(id: clientId, secret: clientSecret), session: session)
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

    /// `POST /v1/media`: streams the file to R2 and returns where it was stored.
    public func uploadMedia(file: URL, mime: String) async throws -> UploadedMedia {
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        return try await send(as: UploadedMedia.self, timeout: 300) {
            var r = URLRequest(url: url("/v1/media"))
            r.httpMethod = "POST"
            r.setValue(mime, forHTTPHeaderField: "Content-Type")
            r.setValue(String(size), forHTTPHeaderField: "Content-Length")
            r.httpBodyStream = InputStream(url: file)
            return r
        }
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
        try await send(as: type) { request }
    }

    /// `make` builds the request afresh for the retry, so a body stream is never read twice.
    func send<T: Decodable>(as type: T.Type, timeout: TimeInterval = 30, _ make: () throws -> URLRequest) async throws -> T {
        var (data, status) = try await perform(make(), timeout: timeout)
        if status == 401, case .oauth(let oauth) = credentials {
            // The access token may have been revoked or expired early: refresh once and retry.
            try await oauth.refresh()
            (data, status) = try await perform(make(), timeout: timeout)
        }
        switch status {
        case 200..<300: return try JSONDecoder().decode(T.self, from: data)
        case 401, 403: throw APIError.unauthorized
        case 409: throw APIError.conflict(data)
        default: throw APIError.http(status, String(decoding: data, as: UTF8.self))
        }
    }

    /// `GET /v1/media/:key`: downloads the bytes to `dst`, streaming to disk so large videos never sit in memory.
    public func downloadMedia(key: String, to dst: URL) async throws {
        for attempt in 0..<2 {
            var r = URLRequest(url: url("/v1/media/\(key)"))
            r.timeoutInterval = 300
            try await authorize(&r)
            let tmp: URL, response: URLResponse
            do { (tmp, response) = try await session.download(for: r) } catch is URLError { throw APIError.offline }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 401, attempt == 0, case .oauth(let oauth) = credentials {
                try await oauth.refresh()
                continue
            }
            switch status {
            case 200..<300:
                let fm = FileManager.default
                try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? fm.removeItem(at: dst)
                try fm.moveItem(at: tmp, to: dst)
                return
            case 401, 403: throw APIError.unauthorized
            default: throw APIError.http(status, "")
            }
        }
    }

    func authorize(_ request: inout URLRequest) async throws {
        switch credentials {
        case .serviceToken(let id, let secret):
            request.setValue(id, forHTTPHeaderField: "CF-Access-Client-Id")
            request.setValue(secret, forHTTPHeaderField: "CF-Access-Client-Secret")
        case .oauth(let oauth):
            let token = try await oauth.accessToken()
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }

    func perform(_ request: URLRequest, timeout: TimeInterval = 30) async throws -> (Data, Int) {
        var request = request
        try await authorize(&request)
        request.timeoutInterval = timeout
        do {
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch is URLError {
            throw APIError.offline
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
