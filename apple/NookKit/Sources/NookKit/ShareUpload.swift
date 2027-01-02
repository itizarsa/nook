import Foundation

/// The Share Extension's upload: takes its captures into a throwaway database and pushes them, so a share reaches the
/// server without opening the app. The captures are removed only after the push; on any failure they stay for the
/// app to take in as before.
public enum ShareUpload {
    public static func run(_ captures: PendingCaptures, settings: SyncSettings, session: URLSession = .shared) async -> Bool {
        let oauth = OAuthClient(server: settings.serverURL, store: settings.secrets)
        guard let credentials: Credentials = oauth.tokens != nil ? .oauth(oauth) : settings.serviceToken else { return false }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("upload-\(newID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        do {
            let db = try AppDatabase.inMemory()
            let media = LocalMedia(dir: tmp)
            let store = Store(db)
            let pending = captures.all()
            captures.ingest(into: store, media: media, keep: true)
            // Only those taken in: one that failed to parse stays for the app.
            let taken = try pending.filter { c in
                let asBody = c.task?.destination == .note && c.kind == .text
                return try store.item(asBody ? c.task!.id : c.id) != nil
            }
            let engine = SyncEngine(db: db, client: APIClient(baseURL: settings.serverURL, credentials: credentials, session: session), media: media)
            try await engine.pushOnly()
            for c in taken { captures.remove(c.id) }
            return true
        } catch {
            print("Nook share upload failed: \(error)")
            return false
        }
    }
}

/// Some apps share an image as an archived `UIImage` (a keyed-archive plist), not the image file. Pulls the image
/// bytes out so the file opens everywhere.
public enum ArchivedImage {
    /// Rewrites `url` in place when it holds an archived image; returns `url` either way.
    @discardableResult
    public static func repair(_ url: URL) -> URL {
        guard let head = try? FileHandle(forReadingFrom: url).read(upToCount: 8), head.starts(with: Data("bplist".utf8)),
              let data = try? Data(contentsOf: url), let image = extract(data) else { return url }
        try? image.write(to: url, options: .atomic)
        return url
    }

    /// The largest PNG or JPEG blob among the archive's objects.
    static func extract(_ data: Data) -> Data? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              plist["$archiver"] as? String == "NSKeyedArchiver", let objects = plist["$objects"] as? [Any] else { return nil }
        let png = Data([0x89, 0x50, 0x4E, 0x47]), jpeg = Data([0xFF, 0xD8, 0xFF])
        return objects.compactMap { $0 as? Data }.filter { $0.starts(with: png) || $0.starts(with: jpeg) }.max { $0.count < $1.count }
    }
}
