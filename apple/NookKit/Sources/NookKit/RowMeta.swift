import Foundation

/// The second line of every saved row and card (Mac rows, iPhone rows, Library cards): where the item came from, then
/// the owner's note. One rule for all three, so they agree.
public struct RowMeta: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        /// A page, by its host without `www.`. Never `og:site_name`: some sites put a brand there, some a domain.
        case site(String)
        /// An X post, by its author.
        case post(String)
        case kind(Kind)
        /// A link the server hasn't read yet.
        case fetching
    }

    public var source: Source
    /// The first line of the note, or a note's own text.
    public var note: String?

    /// `fetching`: whether the server could still be reading a link that has no details (signed in and online).
    public init(_ item: Item, fetching: Bool = false) {
        if item.kind == .link {
            if fetching, item.awaitsPreview { source = .fetching }
            else if let author = item.postAuthor { source = .post(author) }
            else { source = .site(item.host ?? "Link") }
        } else {
            source = .kind(item.kind)
        }
        note = item.noteLine
    }

    /// The source in words, for VoiceOver.
    public var label: String {
        switch source {
        case .site(let host): host
        case .post(let author): author
        case .kind(let kind): kind.rawValue.capitalized
        case .fetching: "Fetching details"
        }
    }
}

extension Item {
    /// The link's host without `www.`.
    public var host: String? {
        guard let host = url.flatMap(URL.init(string:))?.host(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// A post on X: `x.com/<handle>/status/<id>`.
    public var isPost: Bool {
        guard kind == .link, let host, ["x.com", "twitter.com", "mobile.twitter.com", "mobile.x.com"].contains(host) else { return false }
        return url.flatMap(URL.init(string:))?.path().contains("/status/") == true
    }

    /// The post's account without the `@`, from the server or the address.
    public var postHandle: String? {
        guard isPost else { return nil }
        if let handle = meta["handle"]?.stringValue, !handle.isEmpty { return handle }
        let first = url.flatMap(URL.init(string:))?.pathComponents.dropFirst().first
        return first == "i" ? nil : first
    }

    /// The post's author by name. Posts saved before the server sent one have it in front of the title ("Mara: Before
    /// I…"); failing that, the handle.
    public var postAuthor: String? {
        guard isPost else { return nil }
        if let author = meta["author"]?.stringValue, !author.isEmpty { return author }
        if let text = meta["description"]?.stringValue, let colon = title.range(of: ": ") {
            let rest = title[colon.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: "…"))
            if !rest.isEmpty, text.hasPrefix(rest) { return String(title[..<colon.lowerBound]) }
        }
        return postHandle.map { "@\($0)" } ?? "X"
    }

    /// The source's own text: a post or a page's summary, or the text read out of an image. Never the owner's note.
    public var sourceText: String? {
        for key in ["text", "description"] {
            if let text = meta[key]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { return text }
        }
        return nil
    }

    /// Only the start of a long post is stored. The server says so in `textState`; posts saved before it sent `text`
    /// hold what X's free endpoint gave, cut at around 280 characters.
    public var isPartialPost: Bool {
        guard isPost else { return false }
        if meta["text"] != nil { return meta["textState"]?.stringValue == "partial" }
        return sourceText.map { $0.count > 240 && $0.hasSuffix("…") } ?? false
    }

    /// A link with no details yet, still titled by its address.
    public var awaitsPreview: Bool {
        kind == .link && meta["previewAt"] == nil && (title.isEmpty || title == url)
    }

    /// The title as rows show it: a link without one by its short address, and an image or video by its kind and date
    /// rather than a file name ("image", "IMG_0412").
    public var displayTitle: String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .link:
            return title.isEmpty || title == url ? Address.short(url ?? "") : title
        case .image, .video:
            let plain = title.lowercased()
            let fileName = plain.wholeMatch(of: /(img|image|photo|video|mov|vid|dsc|pxl)?[-_ ]?[0-9_\-]*(\.[a-z0-9]{3,4})?/) != nil
            guard fileName else { return title }
            let date = Date(timeIntervalSince1970: Double(createdAt) / 1000)
            return "\(kind.rawValue.capitalized), \(date.formatted(.dateTime.day().month(.abbreviated)))"
        default:
            return title.isEmpty ? "Untitled" : title
        }
    }

    /// A link's own text without lines that only repeat its URL (imports wrote `## <url>`).
    public var linkNote: String {
        guard kind == .link, let url else { return body }
        let bare = { (s: String) in s.trimmingCharacters(in: CharacterSet(charactersIn: "# <>").union(.whitespaces)) }
        return body.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { bare(String($0)) != url && bare(String($0)) != url.trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
            .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The note's first line with any words in it, as raw markdown.
    var noteLine: String? {
        linkNote.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !$0.hasPrefix("```") }
            .map { String($0.drop { $0 == "#" }).trimmingCharacters(in: .whitespaces) }
            .flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// A link's address as people read it: no scheme, no `www.`, no trailing slash.
public enum Address {
    /// Longer than `max`, it loses its middle and keeps the host and the last path part.
    public static func short(_ url: String, max: Int = 64) -> String {
        var s = Substring(url)
        for p in ["https://", "http://"] where s.hasPrefix(p) { s = s.dropFirst(p.count) }
        if s.hasPrefix("www.") { s = s.dropFirst(4) }
        if s.hasSuffix("/") { s = s.dropLast() }
        guard s.count > max, let slash = s.firstIndex(of: "/") else { return String(s) }
        let path = s[s.index(after: slash)...].prefix { $0 != "?" && $0 != "#" }
        let host = s[..<slash]
        let last = path.split(separator: "/").last ?? path
        let room = Swift.max(max - host.count - 3, 12)
        let tail = last.count > room ? "\(last.prefix(room - 1))…" : String(last)
        return path.contains("/") ? "\(host)/…/\(tail)" : "\(host)/\(tail)"
    }
}
