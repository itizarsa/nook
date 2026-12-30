import Foundation

/// `@[title](nook://item/<id>)` tokens in item bodies: the `@query` being typed, inserting a picked item, and the ids
/// a body mentions (the server derives links the same way, see `backend/src/domain.ts`).
public enum Mentions {
    /// The `@query` that ends at the cursor: an `@` at the start or after whitespace or `(`, then at least one
    /// character and no line break. Spaces are allowed, so titles with spaces still match.
    public struct Query: Equatable, Sendable {
        /// From the `@` up to the cursor.
        public var range: Range<String.Index>
        public var text: String
        /// Character offset of the `@`, which stays stable across edits after it (used to remember a dismissal).
        public var offset: Int
    }

    static let maxLength = 40

    /// The active query in `text` with the cursor at `cursor` (nil: the end).
    public static func query(in text: String, cursor: String.Index? = nil) -> Query? {
        let cursor = cursor.flatMap { $0 <= text.endIndex ? $0 : nil } ?? text.endIndex
        let before = text[..<cursor]
        guard let at = before.lastIndex(of: "@") else { return nil }
        let typed = before[before.index(after: at)...]
        guard !typed.isEmpty, typed.count <= maxLength, !typed.contains(where: \.isNewline),
              typed.first.map({ !$0.isWhitespace && $0 != "[" }) == true else { return nil }
        if at > text.startIndex {
            let prev = text[text.index(before: at)]
            guard prev.isWhitespace || prev == "(" else { return nil }
        }
        return Query(range: at..<cursor, text: String(typed), offset: text.distance(from: text.startIndex, to: at))
    }

    /// The markdown token for an item; brackets in the title become parentheses so the token stays parseable.
    public static func token(title: String, id: String) -> String {
        "@[\(title.replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")"))](nook://item/\(id))"
    }

    /// Replaces `query` in `text` with the token and a trailing space; returns the cursor after that space.
    @discardableResult
    public static func insert(title: String, id: String, replacing query: Query, in text: inout String) -> String.Index {
        let inserted = token(title: title, id: id) + " "
        let start = text.distance(from: text.startIndex, to: query.range.lowerBound)
        var end = query.range.upperBound
        // Swallow a space already after the cursor, so picking mid-sentence doesn't leave two.
        if end < text.endIndex, text[end] == " " { end = text.index(after: end) }
        text.replaceSubrange(query.range.lowerBound..<end, with: inserted)
        return text.index(text.startIndex, offsetBy: start + inserted.count)
    }

    /// Ids mentioned in a body, in order, without repeats.
    public static func ids(in body: String) -> [String] {
        var ids: [String] = []
        var rest = Substring(body)
        while let at = rest.range(of: "@[") {
            let after = rest[at.upperBound...]
            guard let close = after.range(of: "](nook://item/") else { break }
            let idStart = close.upperBound
            guard let end = after[idStart...].firstIndex(of: ")") else { break }
            let id = String(after[idStart..<end])
            if !id.isEmpty, !id.contains(where: \.isWhitespace), !ids.contains(id) { ids.append(id) }
            rest = after[after.index(after: end)...]
        }
        return ids
    }
}
