import Foundation
import ImageIO

/// The App Group the app and its Share Extension share.
public enum AppGroup {
    /// The group declared in the entitlements files.
    public static let identifier = "group.me.arshath.nook"

    /// The shared container, or nil when the build carries no App Group entitlement.
    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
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
    /// Set when the share was sent to Do, Plan, Today or Note: the capture becomes a Library item and the task (or
    /// note) mentions it; shared text sent to Note becomes the note's body. Nil (and absent from files written by
    /// v0.2.1) keeps a plain Inbox item.
    public var task: TaskTarget?
    /// Tags picked in the share sheet, without `#`. On the item, or on the task or note when there is one. Absent from
    /// files written before the sheet had tags.
    public var tags: [String]?

    /// The task (or, for Note, the note) a share becomes. Every capture from one share names the same target, so it
    /// is made once and mentions each of them.
    public struct TaskTarget: Codable, Hashable, Sendable {
        public var id: String
        public var title: String
        public var destination: CaptureDestination

        public init(id: String = newID(), title: String, destination: CaptureDestination) {
            self.id = id
            self.title = title
            self.destination = destination
        }
    }

    public init(id: String = newID(), kind: Kind, title: String? = nil, text: String? = nil, url: String? = nil,
                note: String? = nil, mediaFile: String? = nil, mime: String? = nil, createdAt: Millis = nowMillis(),
                task: TaskTarget? = nil, tags: [String]? = nil) {
        self.id = id
        self.kind = kind
        self.title = title
        self.text = text
        self.url = url
        self.note = note
        self.mediaFile = mediaFile
        self.mime = mime
        self.createdAt = createdAt
        self.task = task
        self.tags = tags
    }

    /// The title its item gets when none was typed: the page title or URL, the text's first line, or the
    /// file name. The Share Extension prefills its title field with it.
    public var suggestedTitle: String {
        if let title, !title.isEmpty { return title }
        switch kind {
        case .link: return LinkCleaner.clean(url ?? "")
        case .text:
            let text = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return String((text.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? "").prefix(80))
        case .image: return "Image"
        case .video: return "Video"
        }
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
        AppGroup.containerURL.map { PendingCaptures(dir: $0.appendingPathComponent("Captures", isDirectory: true)) }
        #else
        nil
        #endif
    }

    /// `Captures/` beside the database in Application Support: where the Mac app leaves the files and links dropped or
    /// pasted onto it, so they take the Share Extension's path into the Inbox.
    public static func onDisk() throws -> PendingCaptures {
        let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Nook/Captures", isDirectory: true)
        return PendingCaptures(dir: dir)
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

    /// Turns every pending capture into its item, then deletes the capture. A plain capture becomes an Inbox item;
    /// one sent to Do, Plan, Today or Note becomes a Library item mentioned by its task or note (shared text sent to
    /// Note becomes the note's body instead). Returns the items stored now.
    @discardableResult
    /// `keep` leaves the captures on disk (the Share Extension removes them only once uploaded).
    public func ingest(into store: Store, media: LocalMedia, now: Date = Date(), calendar: Calendar = .current, keep: Bool = false) -> [Item] {
        var stored: [Item] = []
        for capture in all() {
            do {
                if let target = capture.task, target.destination == .note, capture.kind == .text {
                    // Shared text sent to Note is the note's body, not an item of its own.
                    stored.append(try Self.add(Self.item(for: capture, mediaURL: nil).body, fallbackTitle: capture.suggestedTitle,
                                               note: capture.note, tags: capture.tags, to: target, store: store, now: now, calendar: calendar))
                } else if try store.item(capture.id) == nil {
                    if let src = mediaURL(capture) { try media.copy(src, for: capture.id) }
                    let item = Self.item(for: capture, mediaURL: mediaURL(capture))
                    // The task first: if the app dies before the item is stored, the next run finds the mention
                    // already there and only stores the item.
                    if let target = capture.task { stored.append(try Self.attach(item, note: capture.note, tags: capture.tags, to: target, store: store, now: now, calendar: calendar)) }
                    stored.append(try store.save(item))
                }
                if !keep { remove(capture.id) }
            } catch {
                print("Nook could not take in capture \(capture.id): \(error)")
            }
        }
        return stored
    }

    /// Makes the share's task (or note, for Note), set up as the capture bar sets one up for the same pill, or adds
    /// the mention of `item` to the one another capture of the share already made.
    static func attach(_ item: Item, note: String?, tags: [String]? = nil, to target: PendingCapture.TaskTarget, store: Store, now: Date, calendar: Calendar) throws -> Item {
        // The server derives this link from the body on push; keep it locally now so the backlink shows offline.
        try store.db.writer.write { try MentionLink(fromId: target.id, toId: item.id).save($0) }
        let mention = Mentions.token(title: item.title, id: item.id)
        return try add(mention, fallbackTitle: item.title, note: note, tags: tags, to: target, store: store, now: now, calendar: calendar)
    }

    /// Adds `piece` (a mention, or shared text for a note) to the share's task or note, making it first if needed.
    /// Mentions stack one per line; anything else gets its own paragraph. A piece already there is not added again.
    static func add(_ piece: String, fallbackTitle: String, note: String?, tags: [String]?, to target: PendingCapture.TaskTarget,
                    store: Store, now: Date, calendar: Calendar) throws -> Item {
        if var existing = try store.item(target.id) {
            guard !piece.isEmpty, !existing.body.contains(piece) else { return existing }
            let mentions = piece.hasPrefix("@[") && existing.body.split(separator: "\n").last?.hasPrefix("@[") == true
            existing.body += existing.body.isEmpty ? piece : (mentions ? "\n" : "\n\n") + piece
            return try store.save(existing)
        }
        let note = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let typed = target.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = typed.isEmpty ? fallbackTitle : typed
        let body = [note, piece].filter { !$0.isEmpty }.joined(separator: "\n\n")
        if target.destination == .note {
            // Filed straight into Notes, never the Inbox.
            var made = Item(id: target.id, kind: .note, title: title, body: body)
            made.tags = Tags.clean(tags ?? [])
            return try store.save(made)
        }
        return try store.addTask(id: target.id, title: title, body: body, quadrant: target.destination.taskQuadrant ?? .do, tags: tags ?? [],
                                 today: target.destination == .today ? now : nil, calendar: calendar)
    }

    static func item(for c: PendingCapture, mediaURL: URL?) -> Item {
        // Sent to a task, the note goes on the task and the item waits in the Library, not the Inbox.
        let note = c.task == nil ? c.note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" : ""
        let inboxAt: Millis? = c.task == nil ? nowMillis() : nil
        let title = c.suggestedTitle
        func item(_ kind: Kind, body: String = note, meta: JSONObject = [:]) -> Item {
            var item = Item(id: c.id, kind: kind, title: title, body: body, meta: meta, inboxAt: inboxAt, createdAt: c.createdAt)
            // A task or note has the tags itself; its attachments don't repeat them.
            if c.task == nil, let tags = c.tags { item.tags = Tags.clean(tags) }
            return item
        }
        switch c.kind {
        case .link:
            let url = LinkCleaner.clean(c.url ?? "")
            let host = URL(string: url)?.host() ?? ""
            return item(.link, meta: ["url": .string(url), "siteName": .string(host)])
        case .text:
            let text = (c.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return item(.text, body: [text, note].filter { !$0.isEmpty }.joined(separator: "\n\n"))
        case .image, .video:
            var meta: JSONObject = ["mime": .string(c.mime ?? (c.kind == .image ? "image/jpeg" : "video/mp4"))]
            if let mediaURL, let size = try? mediaURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                meta["bytes"] = .number(Double(size))
            }
            if c.kind == .image, let mediaURL, let (w, h) = imageSize(mediaURL) {
                meta["width"] = .number(Double(w))
                meta["height"] = .number(Double(h))
            }
            return item(c.kind == .image ? .image : .video, meta: meta)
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
