import Foundation
import ImageIO

/// The App Group the app and its Share Extension share.
public enum AppGroup {
    /// The group declared in the entitlements files.
    public static let declared = "group.dev.itizarsa.nook"

    /// The group to open. AltStore re-signs the group as `<declared>.<TEAMID>` for the free team and lists the
    /// real IDs under `ALTAppGroups` in each bundle's Info.plist; signed any other way, it is `declared`.
    public static func identifier(info: [String: Any]? = Bundle.main.infoDictionary) -> String {
        let groups = info?["ALTAppGroups"] as? [String] ?? []
        return groups.first { $0.hasPrefix(declared) } ?? groups.first ?? declared
    }

    /// The shared container, or nil when the build carries no App Group entitlement.
    public static func containerURL(info: [String: Any]? = Bundle.main.infoDictionary) -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier(info: info))
    }
}

/// One share from the Share Extension, waiting for the app to take it into the Inbox.
public struct PendingCapture: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case link, text, image, video }

    /// Also the id of the Inbox item it becomes, so taking it in twice stores one item.
    public var id: String
    public var kind: Kind
    public var title: String?
    public var text: String?
    public var url: String?
    public var note: String?
    /// The media file's name inside the capture's folder.
    public var mediaFile: String?
    public var mime: String?
    public var createdAt: Millis

    public init(id: String = newID(), kind: Kind, title: String? = nil, text: String? = nil, url: String? = nil,
                note: String? = nil, mediaFile: String? = nil, mime: String? = nil, createdAt: Millis = nowMillis()) {
        self.id = id
        self.kind = kind
        self.title = title
        self.text = text
        self.url = url
        self.note = note
        self.mediaFile = mediaFile
        self.mime = mime
        self.createdAt = createdAt
    }
}

/// Pending captures on disk: `<dir>/<id>/capture.json` plus the media file. The extension writes them; the app
/// takes them in and deletes each one once its item is stored locally.
public struct PendingCaptures: Sendable {
    public let dir: URL

    public init(dir: URL) { self.dir = dir }

    /// `Captures/` in the App Group container. iOS only: the Mac app has no Share Extension, and asking macOS for
    /// a group container the app isn't entitled to prompts for access to other apps' data.
    public static func shared() -> PendingCaptures? {
        #if os(iOS)
        AppGroup.containerURL().map { PendingCaptures(dir: $0.appendingPathComponent("Captures", isDirectory: true)) }
        #else
        nil
        #endif
    }

    /// Writes a capture, moving `media` in. The folder appears under its final name only when complete.
    public func add(_ capture: PendingCapture, media: URL? = nil) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let tmp = dir.appendingPathComponent(".tmp-\(capture.id)", isDirectory: true)
        try? fm.removeItem(at: tmp)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        var capture = capture
        if let media {
            let ext = media.pathExtension
            let name = ext.isEmpty ? "media" : "media.\(ext)"
            try fm.moveItem(at: media, to: tmp.appendingPathComponent(name))
            capture.mediaFile = name
        }
        try JSONEncoder().encode(capture).write(to: tmp.appendingPathComponent("capture.json"), options: .atomic)
        try fm.moveItem(at: tmp, to: dir.appendingPathComponent(capture.id, isDirectory: true))
    }

    /// Complete captures, oldest first. Unreadable folders are skipped.
    public func all() -> [PendingCapture] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { !$0.hasPrefix(".") }.compactMap { name in
            let json = dir.appendingPathComponent(name).appendingPathComponent("capture.json")
            return (try? Data(contentsOf: json)).flatMap { try? JSONDecoder().decode(PendingCapture.self, from: $0) }
        }.sorted { $0.createdAt < $1.createdAt }
    }

    public func mediaURL(_ capture: PendingCapture) -> URL? {
        capture.mediaFile.map { dir.appendingPathComponent(capture.id).appendingPathComponent($0) }
    }

    public func remove(_ id: String) {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(id, isDirectory: true))
    }

    /// Turns every pending capture into an Inbox item, then deletes the capture. Returns the items stored now.
    @discardableResult
    public func ingest(into store: Store, media: LocalMedia) -> [Item] {
        var stored: [Item] = []
        for capture in all() {
            do {
                if try store.item(capture.id) == nil {
                    if let src = mediaURL(capture) { try media.copy(src, for: capture.id) }
                    stored.append(try store.save(Self.item(for: capture, mediaURL: mediaURL(capture))))
                }
                remove(capture.id)
            } catch {
                print("Nook could not take in capture \(capture.id): \(error)")
            }
        }
        return stored
    }

    static func item(for c: PendingCapture, mediaURL: URL?) -> Item {
        let note = c.note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let now = nowMillis()
        func item(_ kind: Kind, _ title: String, body: String = note, meta: JSONObject = [:]) -> Item {
            Item(id: c.id, kind: kind, title: title, body: body, meta: meta, inboxAt: now, createdAt: c.createdAt)
        }
        switch c.kind {
        case .link:
            let url = c.url ?? ""
            let host = URL(string: url)?.host() ?? ""
            return item(.link, c.title.flatMap { $0.isEmpty ? nil : $0 } ?? url, meta: ["url": .string(url), "siteName": .string(host)])
        case .text:
            let text = (c.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let first = text.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
            let title = c.title.flatMap { $0.isEmpty ? nil : $0 } ?? String(first.prefix(80))
            return item(.text, title, body: [text, note].filter { !$0.isEmpty }.joined(separator: "\n\n"))
        case .image, .video:
            var meta: JSONObject = ["mime": .string(c.mime ?? (c.kind == .image ? "image/jpeg" : "video/mp4"))]
            if let mediaURL, let size = try? mediaURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                meta["bytes"] = .number(Double(size))
            }
            if c.kind == .image, let mediaURL, let (w, h) = imageSize(mediaURL) {
                meta["width"] = .number(Double(w))
                meta["height"] = .number(Double(h))
            }
            let fallback = c.kind == .image ? "Image" : "Video"
            return item(c.kind == .image ? .image : .video, c.title.flatMap { $0.isEmpty ? nil : $0 } ?? fallback, meta: meta)
        }
    }

    static func imageSize(_ url: URL) -> (Int, Int)? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (w, h)
    }
}

/// Full copies of captured media kept by the app until sync uploads them (`POST /v1/media`), one file per item id.
public struct LocalMedia: Sendable {
    public let dir: URL

    public init(dir: URL) { self.dir = dir }

    /// `Media/` next to the database in Application Support.
    public static func onDisk() throws -> LocalMedia {
        let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Nook/Media", isDirectory: true)
        return LocalMedia(dir: dir)
    }

    public func url(for itemID: String) -> URL { dir.appendingPathComponent(itemID) }

    public func file(for itemID: String) -> URL? {
        let url = url(for: itemID)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func copy(_ src: URL, for itemID: String) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let dst = url(for: itemID)
        try? fm.removeItem(at: dst)
        try fm.copyItem(at: src, to: dst)
    }
}
