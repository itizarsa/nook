import Foundation

/// Inline styling for the Scratchpad's Typora-style editor: where each markdown construct sits in the text, as UTF-16
/// ranges an `NSTextStorage` takes. The editor shows markdown syntax (`#`, `**`, `[`…`](url)`, fences) only on the
/// lines the selection touches; everywhere else syntax is `.hidden`.
public enum LiveMarkdown {
    public enum Style: Equatable, Sendable {
        case heading(Int)
        case bold
        case italic
        case strike
        case code
        /// A line inside a fenced or 4-space-indented code block.
        case codeBlock
        case link(String)
        case quote
        /// A list marker (`-`, `*`, `1.`) or a checkbox (`[ ]`, `[x]`); stays visible.
        case marker
        /// A ticked checklist item's text.
        case done
        /// Syntax on an active line: shown, dimmed.
        case syntax
        /// Syntax on any other line: collapsed out of sight.
        case hidden
    }

    public struct Span: Equatable, Sendable {
        public var range: NSRange
        public var style: Style
        public init(_ location: Int, _ length: Int, _ style: Style) {
            range = NSRange(location: location, length: length)
            self.style = style
        }
    }

    /// Spans for `text`. Lines that intersect `selection` show their syntax.
    public static func spans(_ text: String, selection: NSRange = NSRange(location: NSNotFound, length: 0)) -> [Span] {
        let ns = text as NSString
        var out: [Span] = []
        var fenced = false
        var location = 0
        while location <= ns.length {
            let line = ns.lineRange(for: NSRange(location: location, length: 0))
            var content = line
            // Drop the line break.
            while content.length > 0, let c = Unicode.Scalar(ns.character(at: content.upperBound - 1)), c == "\n" || c == "\r" {
                content.length -= 1
            }
            let active = selection.location != NSNotFound
                && selection.location <= line.upperBound && selection.upperBound >= line.location
                && !(selection.length == 0 && selection.location == line.upperBound && line.length > content.length)
            let hide: Style = active ? .syntax : .hidden
            let str = ns.substring(with: content)
            let trimmed = str.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                out.append(Span(content.location, content.length, hide))
                fenced.toggle()
            } else if fenced {
                if content.length > 0 { out.append(Span(content.location, content.length, .codeBlock)) }
            } else {
                block(str, at: content.location, hide: hide, into: &out)
            }
            if line.upperBound >= ns.length { break }
            location = line.upperBound
        }
        return out
    }

    static func block(_ line: String, at base: Int, hide: Style, into out: inout [Span]) {
        let ns = line as NSString
        if ns.length == 0 { return }
        if line.hasPrefix("    ") || line.hasPrefix("\t"), !isListLine(line) {
            out.append(Span(base, ns.length, .codeBlock))
            return
        }
        if let m = first(#"^(#{1,6})[ \t]+"#, in: line) {
            let level = m.range(at: 1).length
            out.append(Span(base, m.range.length, hide))
            out.append(Span(base + m.range.length, ns.length - m.range.length, .heading(level)))
            inline(ns.substring(from: m.range.length), at: base + m.range.length, hide: hide, into: &out)
            return
        }
        if let m = first(#"^>[ \t]?"#, in: line) {
            out.append(Span(base, m.range.length, hide))
            out.append(Span(base + m.range.length, ns.length - m.range.length, .quote))
            inline(ns.substring(from: m.range.length), at: base + m.range.length, hide: hide, into: &out)
            return
        }
        if let m = first(#"^[ \t]*[-*+][ \t]+\[([ xX])\][ \t]+"#, in: line) {
            let box = m.range(at: 1)
            out.append(Span(base + box.location - 1, 3, .marker))
            if ns.substring(with: box) != " " { out.append(Span(base + m.range.length, ns.length - m.range.length, .done)) }
            inline(ns.substring(from: m.range.length), at: base + m.range.length, hide: hide, into: &out)
            return
        }
        if let m = first(#"^[ \t]*([-*+]|\d{1,9}[.)])[ \t]+"#, in: line) {
            let marker = m.range(at: 1)
            out.append(Span(base + marker.location, marker.length, .marker))
            inline(ns.substring(from: m.range.length), at: base + m.range.length, hide: hide, into: &out)
            return
        }
        inline(line, at: base, hide: hide, into: &out)
    }

    static func isListLine(_ line: String) -> Bool { first(#"^[ \t]*([-*+]|\d{1,9}[.)])[ \t]+"#, in: line) != nil }

    /// Inline code first, so `**` inside backticks stays literal; then links, emphasis and bare URLs outside code.
    static func inline(_ text: String, at base: Int, hide: Style, into out: inout [Span]) {
        let ns = text as NSString
        var taken: [NSRange] = []
        func free(_ r: NSRange) -> Bool { !taken.contains { NSIntersectionRange($0, r).length > 0 } }

        for m in all(#"(`+)([^`]+?)\1"#, in: text) {
            let tick = m.range(at: 1).length
            out.append(Span(base + m.range.location, tick, hide))
            out.append(Span(base + m.range.location + tick, m.range(at: 2).length, .code))
            out.append(Span(base + m.range.upperBound - tick, tick, hide))
            taken.append(m.range)
        }
        // `[text](url)`, and `@[title](nook://item/<id>)` mentions.
        for m in all(#"@?\[([^\]\n]+)\]\(([^)\s]+)\)"#, in: text) where free(m.range) {
            let label = m.range(at: 1)
            let url = ns.substring(with: m.range(at: 2))
            out.append(Span(base + m.range.location, label.location - m.range.location, hide))
            out.append(Span(base + label.location, label.length, .link(url)))
            out.append(Span(base + label.upperBound, m.range.upperBound - label.upperBound, hide))
            taken.append(m.range)
        }
        let emphasis: [(String, Int, Style)] = [
            (#"(?<![*\w])\*\*(?=\S)(.+?)(?<=\S)\*\*(?![*\w])"#, 2, .bold),
            (#"(?<![_\w])__(?=\S)(.+?)(?<=\S)__(?![_\w])"#, 2, .bold),
            (#"~~(?=\S)(.+?)(?<=\S)~~"#, 2, .strike),
            (#"(?<![*\w])\*(?=[^\s*])(.+?)(?<=[^\s*])\*(?![*\w])"#, 1, .italic),
            (#"(?<![_\w])_(?=[^\s_])(.+?)(?<=[^\s_])_(?![_\w])"#, 1, .italic),
        ]
        for (pattern, width, style) in emphasis {
            for m in all(pattern, in: text) where free(m.range) {
                out.append(Span(base + m.range.location, width, hide))
                out.append(Span(base + m.range.location + width, m.range.length - 2 * width, style))
                out.append(Span(base + m.range.upperBound - width, width, hide))
                taken.append(m.range)
            }
        }
        for m in all(#"https?://[^\s)\]>]+"#, in: text) where free(m.range) {
            out.append(Span(base + m.range.location, m.range.length, .link(ns.substring(with: m.range))))
        }
    }

    // MARK: Regex

    nonisolated(unsafe) static var cache: [String: NSRegularExpression] = [:]
    static let lock = NSLock()

    static func regex(_ pattern: String) -> NSRegularExpression {
        lock.lock(); defer { lock.unlock() }
        if let r = cache[pattern] { return r }
        let r = try! NSRegularExpression(pattern: pattern)
        cache[pattern] = r
        return r
    }

    static func first(_ pattern: String, in text: String) -> NSTextCheckingResult? {
        regex(pattern).firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }

    static func all(_ pattern: String, in text: String) -> [NSTextCheckingResult] {
        regex(pattern).matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }

    /// Ticks or unticks a checkbox (the `[ ]` / `[x]` at `location`): the new text, or nil if no box is there.
    public static func toggleBox(_ text: String, at location: Int) -> String? {
        let ns = text as NSString
        let line = ns.lineRange(for: NSRange(location: min(location, ns.length), length: 0))
        guard let m = first(#"^[ \t]*[-*+][ \t]+\[([ xX])\]"#, in: ns.substring(with: line)) else { return nil }
        let box = NSRange(location: line.location + m.range(at: 1).location, length: 1)
        guard location >= box.location - 1, location <= box.upperBound + 1 else { return nil }
        return ns.replacingCharacters(in: box, with: ns.substring(with: box) == " " ? "x" : " ")
    }
}
