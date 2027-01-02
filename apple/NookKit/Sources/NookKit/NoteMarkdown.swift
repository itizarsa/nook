import Foundation

/// The markdown subset note bodies use (what the Apple Notes import writes, plus what the editors type): `#` headings,
/// `-`/`*` and `1.` lists and `- [ ]` checklists nested by indent (2 spaces a level), 4-space or fenced code lines,
/// and paragraphs whose inline text holds mentions, `[text](url)` links and bare URLs.
public enum NoteMarkdown {
    public enum Block: Equatable, Sendable {
        case paragraph(String)
        case heading(String, level: Int)
        case bullet(String, depth: Int)
        case numbered(String, number: String, depth: Int)
        /// `line` is the body line the box sits on, which `toggle` rewrites.
        case check(String, checked: Bool, depth: Int, line: Int)
        /// Consecutive code lines, joined by newlines.
        case code(String)
    }

    public enum Inline: Equatable, Sendable {
        case text(String)
        case mention(title: String, id: String)
        case link(text: String, url: String)
    }

    public static func blocks(_ body: String) -> [Block] {
        var out: [Block] = []
        var para: [String] = []
        var code: [String] = []
        var fenced = false
        func flushPara() { if !para.isEmpty { out.append(.paragraph(para.joined(separator: " "))); para = [] } }
        func flushCode() { if !code.isEmpty { out.append(.code(code.joined(separator: "\n"))); code = [] } }

        for (i, raw) in body.components(separatedBy: "\n").enumerated() {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                flushPara()
                if fenced { flushCode() }
                fenced.toggle()
                continue
            }
            if fenced { code.append(raw); continue }

            let indent = indentWidth(raw)
            let depth = indent / 2
            if trimmed.isEmpty { flushPara(); flushCode(); continue }
            if let item = listItem(trimmed) {
                flushPara(); flushCode()
                switch item {
                case .check(let text, let on): out.append(.check(text, checked: on, depth: depth, line: i))
                case .bullet(let text): out.append(.bullet(text, depth: depth))
                case .numbered(let text, let n): out.append(.numbered(text, number: n, depth: depth))
                }
                continue
            }
            if indent >= 4 {
                flushPara()
                code.append(String(raw.dropFirst(raw.hasPrefix("\t") ? 1 : 4)))
                continue
            }
            flushCode()
            if let (level, text) = heading(trimmed) {
                flushPara()
                out.append(.heading(text, level: level))
            } else {
                para.append(trimmed)
            }
        }
        flushPara(); flushCode()
        return out
    }

    /// Ticks or unticks the checkbox on body line `line`; any other line comes back unchanged.
    public static func toggle(_ body: String, line: Int) -> String {
        var lines = body.components(separatedBy: "\n")
        guard lines.indices.contains(line) else { return body }
        let l = lines[line]
        let lead = l.prefix { $0 == " " || $0 == "\t" }
        let rest = l.dropFirst(lead.count)
        guard rest.count >= 5, "-*".contains(rest.first!), rest.dropFirst().hasPrefix(" [") else { return body }
        let box = rest.index(rest.startIndex, offsetBy: 3)
        let mark: String
        switch rest[box] {
        case " ": mark = "x"
        case "x", "X": mark = " "
        default: return body
        }
        guard rest[rest.index(after: box)] == "]" else { return body }
        var new = rest
        new.replaceSubrange(box...box, with: mark)
        lines[line] = String(lead) + String(new)
        return lines.joined(separator: "\n")
    }

    /// How many of a body's checkboxes are ticked; nil without any.
    public static func progress(_ body: String) -> (done: Int, total: Int)? {
        let boxes = blocks(body).compactMap { if case .check(_, let on, _, _) = $0 { on } else { nil } }
        return boxes.isEmpty ? nil : (boxes.filter { $0 }.count, boxes.count)
    }

    /// `body` with an empty checkbox on a new last line, where the Checklist button starts.
    public static func addingCheck(_ body: String) -> String {
        let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return (text.isEmpty ? "" : text + "\n\n") + "- [ ] "
    }

    /// Return typed in a list, `caret` characters in: the next item's marker on a new line, or, on an item with no text,
    /// the marker gone and the list over. Nil outside a list.
    public static func continueList(_ body: String, at caret: Int) -> (body: String, caret: Int)? {
        let chars = Array(body)
        guard (0...chars.count).contains(caret) else { return nil }
        let start = (chars[..<caret].lastIndex(of: "\n") ?? -1) + 1
        let end = chars[caret...].firstIndex(of: "\n") ?? chars.count
        guard let m = String(chars[start..<caret]).wholeMatch(of: /([ \t]*)([-*•]|[0-9]{1,3}[.)]) (\[[ xX]\] ?)?(.*)/) else { return nil }
        if m.4.allSatisfy(\.isWhitespace), chars[caret..<end].allSatisfy(\.isWhitespace) {
            return (String(chars[..<start]) + String(chars[end...]), start)
        }
        var marker = String(m.2)
        if let n = Int(marker.dropLast()) { marker = "\(n + 1)\(marker.last!)" }
        let insert = "\n\(m.1)\(marker) " + (m.3 == nil ? "" : "[ ] ")
        return (String(chars[..<caret]) + insert + String(chars[caret...]), caret + insert.count)
    }

    /// Where one newline was typed to turn `old` into `new`, for editors that only report the change.
    public static func typedNewline(from old: String, to new: String) -> Int? {
        let (a, b) = (Array(old), Array(new))
        guard b.count == a.count + 1 else { return nil }
        let i = zip(a, b).prefix { $0 == $1 }.count
        return b[i] == "\n" && a[i...] == b[(i + 1)...] ? i : nil
    }

    /// Splits inline text into plain runs, mentions, markdown links and bare URLs.
    public static func inlines(_ text: String) -> [Inline] {
        var out: [Inline] = []
        var plain = ""
        func flush() { if !plain.isEmpty { out.append(.text(plain)); plain = "" } }
        var i = text.startIndex
        while i < text.endIndex {
            let rest = text[i...]
            if rest.hasPrefix("@["), let (title, target, end) = bracketLink(text, from: text.index(after: i)),
               target.hasPrefix("nook://item/") {
                flush()
                out.append(.mention(title: title, id: String(target.dropFirst("nook://item/".count))))
                i = end
                continue
            }
            if rest.hasPrefix("["), let (label, target, end) = bracketLink(text, from: i), isWebURL(target) {
                flush()
                out.append(.link(text: label.isEmpty ? target : label, url: target))
                i = end
                continue
            }
            if (rest.hasPrefix("https://") || rest.hasPrefix("http://")),
               i == text.startIndex || !text[text.index(before: i)].isLetter {
                var end = rest.firstIndex { $0.isWhitespace || $0 == "<" || $0 == ">" } ?? text.endIndex
                // Trailing punctuation belongs to the sentence, and so does a `)` the URL didn't open.
                while end > i, let last = text[..<end].last {
                    let url = text[i..<end]
                    let unbalanced = last == ")" && url.filter { $0 == ")" }.count > url.filter { $0 == "(" }.count
                    guard ".,;:!?'\"".contains(last) || unbalanced else { break }
                    end = text.index(before: end)
                }
                let url = String(text[i..<end])
                if url.count > "https://".count {
                    flush()
                    out.append(.link(text: url, url: url))
                    i = end
                    continue
                }
            }
            plain.append(text[i])
            i = text.index(after: i)
        }
        flush()
        return out
    }

    // MARK: Pieces

    enum ListItem { case check(String, Bool), bullet(String), numbered(String, String) }

    static func listItem(_ t: String) -> ListItem? {
        for marker in ["- ", "* ", "• "] where t.hasPrefix(marker) {
            let rest = t.dropFirst(2)
            if rest.hasPrefix("[ ] ") || rest == "[ ]" { return .check(String(rest.dropFirst(3)).trimmingCharacters(in: .whitespaces), false) }
            if rest.lowercased().hasPrefix("[x] ") || rest.lowercased() == "[x]" {
                return .check(String(rest.dropFirst(3)).trimmingCharacters(in: .whitespaces), true)
            }
            return .bullet(String(rest))
        }
        let digits = t.prefix { $0.isASCII && $0.isNumber }
        if !digits.isEmpty, digits.count <= 3 {
            let after = t.dropFirst(digits.count)
            if after.hasPrefix(". ") || after.hasPrefix(") ") { return .numbered(String(after.dropFirst(2)), String(digits)) }
        }
        return nil
    }

    static func heading(_ t: String) -> (Int, String)? {
        let hashes = t.prefix { $0 == "#" }
        guard (1...6).contains(hashes.count), t.dropFirst(hashes.count).first == " " else { return nil }
        return (hashes.count, t.dropFirst(hashes.count).trimmingCharacters(in: .whitespaces))
    }

    static func indentWidth(_ line: String) -> Int {
        var n = 0
        for c in line {
            if c == " " { n += 1 } else if c == "\t" { n += 4 } else { break }
        }
        return n
    }

    /// `[label](target)` starting at `from` (the `[`): label, target and the index after `)`.
    static func bracketLink(_ s: String, from: String.Index) -> (String, String, String.Index)? {
        guard s[from] == "[" else { return nil }
        let labelStart = s.index(after: from)
        guard let close = s[labelStart...].range(of: "]("),
              !s[labelStart..<close.lowerBound].contains("\n"),
              let end = s[close.upperBound...].firstIndex(of: ")") else { return nil }
        let target = String(s[close.upperBound..<end])
        guard !target.contains(where: \.isWhitespace) else { return nil }
        return (String(s[labelStart..<close.lowerBound]), target, s.index(after: end))
    }

    static func isWebURL(_ s: String) -> Bool { s.hasPrefix("https://") || s.hasPrefix("http://") || s.hasPrefix("mailto:") }
}
