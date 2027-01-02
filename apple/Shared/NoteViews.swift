import NookKit
import SwiftUI

/// What a mention points at, which decides its token's icon and colour.
enum MentionKind: Equatable {
    case task(Quadrant), link, note, day

    init(_ item: Item?) {
        guard let item else { self = .link; return }
        if item.kind == .task { self = .task(item.quadrant ?? .drop) }
        else if item.day != nil { self = .day }
        else if item.kind == .note { self = .note }
        else { self = .link }
    }

    var icon: String {
        switch self {
        case .task: "checkmark.circle"
        case .link: "link"
        case .note: "doc.text"
        case .day: "sun.horizon"
        }
    }

    var color: Color {
        switch self {
        case .task(let q): Theme.q(q)
        case .link: Theme.cobalt
        case .note: Theme.ink2
        case .day: Theme.q(.delegate)
        }
    }

    var fill: Color {
        switch self {
        case .task(let q): Theme.qTint(q)
        case .link: Theme.cobaltTint
        case .note: Theme.subtle
        case .day: Theme.qTint(.delegate)
        }
    }
}

extension Item {
    /// How a mention or backlink names this item: day notes by their date, "Tue 22 Dec".
    var mentionTitle: String {
        guard let day, let date = dayFormatter.date(from: day) else { return title }
        return dayLabel.string(from: date)
    }
}

private let dayLabel: DateFormatter = {
    let f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate("EEEdMMM")
    f.dateFormat = f.dateFormat.replacingOccurrences(of: ",", with: "")
    return f
}()

private let dayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd"
    f.locale = Locale(identifier: "en_US_POSIX")
    return f
}()

/// An inline `@mention`: icon and title on the target's tint.
struct MentionToken: View {
    let title: String
    let kind: MentionKind
    var size: CGFloat = 13

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: kind.icon).font(.system(size: size * 0.85, weight: .semibold))
            Text(title).font(.system(size: size, weight: .medium)).lineLimit(1)
        }
        .foregroundStyle(kind.color)
        .padding(.horizontal, size >= 13 ? 6.5 : 6).padding(.vertical, size >= 13 ? 2.5 : 2)
        .background(kind.fill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(kind == .note ? Theme.line : .clear, lineWidth: 0.75))
    }
}

struct ChecklistRow: View {
    let text: String
    let checked: Bool
    var compact = false
    let toggle: () -> Void

    var body: some View {
        let rich = NoteMarkdown.inlines(text).contains { if case .text = $0 { false } else { true } }
        if rich {
            // Links and mentions keep their own taps: only the box toggles.
            HStack(alignment: .top, spacing: compact ? 9 : 10) {
                Button(action: toggle) { box.padding(.top, 2).contentShape(Rectangle()) }
                    .buttonStyle(.plain).clickable()
                    .accessibilityLabel(plainText(text))
                    .accessibilityValue(checked ? "checked" : "unchecked")
                MentionFlow(text, size: compact ? 14 : 14.5, done: checked)
            }
        } else {
            Button(action: toggle) {
                HStack(alignment: .top, spacing: compact ? 9 : 10) {
                    box.padding(.top, 2)
                    Text(plainText(text)).font(.system(size: compact ? 14 : 14.5))
                        .foregroundStyle(checked ? Theme.ink3 : Theme.ink)
                        .strikethrough(checked, color: Theme.ink3)
                        .multilineTextAlignment(.leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).clickable()
            .accessibilityLabel(plainText(text))
            .accessibilityValue(checked ? "checked" : "unchecked")
        }
    }

    var box: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(checked ? Theme.cobaltFill : Theme.surface)
            if checked {
                Image(systemName: "checkmark").font(.system(size: compact ? 8.5 : 9, weight: .bold)).foregroundStyle(.white)
            } else {
                RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.strongLine, lineWidth: 1.4)
            }
        }
        .frame(width: compact ? 14.5 : 15, height: compact ? 14.5 : 15)
    }
}

/// The item that mentions this one. With `id` it's a button that opens `nook://item/<id>` through `openURL`, so
/// each app routes it as it routes an @mention.
struct BacklinkCard: View {
    @Environment(\.openURL) var openURL
    let title: String
    let subtitle: String
    let kind: MentionKind
    var compact = false
    var id: String? = nil

    var body: some View {
        if let id, let url = URL(string: "nook://item/\(id)") {
            Button { openURL(url) } label: { card }
                .buttonStyle(.plain).clickable()
                .accessibilityIdentifier("backlink.\(title)")
        } else {
            card
        }
    }

    var card: some View {
        HStack(spacing: 10) {
            Image(systemName: kind.icon).font(.system(size: compact ? 12.5 : 13, weight: .semibold)).foregroundStyle(kind.color)
                .frame(width: compact ? 26 : 28, height: compact ? 26 : 28)
                .background(kind.fill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: compact ? 13 : 13.5, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                Text(subtitle).font(.system(size: compact ? 11.5 : 12)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.ink3)
        }
        .padding(.horizontal, compact ? 10 : 12).padding(.vertical, compact ? 9 : 10)
        .background(compact ? Theme.canvas : Theme.inspector, in: RoundedRectangle(cornerRadius: compact ? 11 : 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: compact ? 11 : 9, style: .continuous).strokeBorder(Theme.line, lineWidth: compact ? 0.75 : 1))
        .contentShape(RoundedRectangle(cornerRadius: compact ? 11 : 9, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// An item linked from a task's note: its thumbnail, title and source. Opens the item.
struct MentionCard: View {
    @Environment(\.openURL) var openURL
    let item: Item

    var body: some View {
        Button { if let url = URL(string: "nook://item/\(item.id)") { openURL(url) } } label: {
            HStack(spacing: 10) {
                KindThumb(item: item, width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.displayTitle).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                    SourceLine(item: item, showsNote: false)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 9)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("linked.\(item.title)")
    }
}

/// A note body (`NoteMarkdown`): headings, paragraphs with mentions, links and inline images, bullet and numbered
/// lists and checklists nested by indent, and code lines.
struct NoteBody: View {
    @Environment(NookModel.self) var model
    let note: Item
    var compact = false
    /// Inside a task's or a saved item's detail: a line that only mentions an item shows as its card.
    var cards = false

    var body: some View {
        let size: CGFloat = compact ? 14 : 14.5
        let indent: CGFloat = compact ? 16 : 18
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(NoteMarkdown.blocks(note.body).enumerated()), id: \.offset) { i, block in
                switch block {
                case .paragraph(let text) where cards && mentioned(text) != nil:
                    if let item = mentioned(text) { MentionCard(item: item).padding(.top, 4).padding(.bottom, 8) }
                case .paragraph(let text):
                    MentionFlow(text, size: size).padding(.bottom, compact ? 12 : 16)
                case .heading(let text, let level):
                    Text(plainText(text))
                        .font(.system(size: level == 1 ? size + 4 : (level == 2 ? size + 1 : size), weight: level == 1 ? .bold : .semibold))
                        .tracking(-0.1).foregroundStyle(level > 2 ? Theme.ink2 : Theme.ink)
                        .padding(.top, i == 0 ? 0 : 4).padding(.bottom, 9)
                        .accessibilityAddTraits(.isHeader)
                case .bullet(let text, let depth):
                    listRow(depth: depth, indent: indent) {
                        Text(depth % 2 == 0 ? "•" : "◦").font(.system(size: size, weight: .bold)).foregroundStyle(Theme.ink3)
                            .frame(width: size * 0.9)
                    } text: { MentionFlow(text, size: size) }
                case .numbered(let text, let number, let depth):
                    listRow(depth: depth, indent: indent) {
                        Text("\(number).").font(.system(size: size)).monospacedDigit().foregroundStyle(Theme.ink3)
                            .frame(minWidth: size * 1.2, alignment: .trailing)
                    } text: { MentionFlow(text, size: size) }
                case .check(let text, let on, let depth, let line):
                    ChecklistRow(text: text, checked: on, compact: compact) { toggle(line) }
                        .padding(.leading, CGFloat(depth) * indent).padding(.bottom, 8)
                case .code(let code):
                    Text(code).font(.system(size: size - 1.5, design: .monospaced)).foregroundStyle(Theme.ink)
                        .lineSpacing(2)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .padding(.bottom, compact ? 12 : 14)
                }
            }
        }
    }

    /// The item a paragraph mentions when that is all it holds.
    func mentioned(_ text: String) -> Item? {
        let parts = NoteMarkdown.inlines(text.trimmingCharacters(in: .whitespaces))
        guard parts.count == 1, case .mention(_, let id) = parts[0], let item = model.item(id), item.kind != .image else { return nil }
        return item
    }

    func listRow<Marker: View, Body: View>(depth: Int, indent: CGFloat, @ViewBuilder marker: () -> Marker,
                                           @ViewBuilder text: () -> Body) -> some View {
        HStack(alignment: .top, spacing: 7) {
            marker()
            text()
        }
        .padding(.leading, CGFloat(depth) * indent).padding(.bottom, 6)
    }

    func toggle(_ line: Int) {
        withAnimation(Motion.snappy) { model.updateBody(note.id, NoteMarkdown.toggle(note.body, line: line)) }
    }
}

extension Item {
    /// "2 of 3 done", for a note with a checklist.
    var checklistText: String? { NoteMarkdown.progress(body).map { "\($0.done) of \($0.total) done" } }
}

extension NookModel {
    /// "Day · “Ship Write the Nook data model doc before lunch…”" for a backlink card.
    func backlinkSubtitle(_ from: Item) -> String {
        let kind = from.day != nil ? "Day" : from.kind.rawValue.capitalized
        var text = plainText(from.body)
        for m in mentions(in: from.body) { text = text.replacingOccurrences(of: m.title, with: m.mentionTitle) }
        return "\(kind) · “\(text)”"
    }

    /// The first prose of a note for list previews, headings and checklists skipped.
    func snippet(_ note: Item) -> String {
        let prose = note.body.components(separatedBy: "\n").filter { l in
            let t = l.trimmingCharacters(in: .whitespaces)
            return !t.isEmpty && !t.hasPrefix("# ") && !t.hasPrefix("##") && !t.hasPrefix("- [") && !t.hasPrefix("```")
        }
        return plainText(prose.joined(separator: " "))
    }

    func editedText(_ note: Item) -> String {
        let date = Date(timeIntervalSince1970: Double(note.updatedAt) / 1000)
        if Calendar.current.isDateInToday(date) { return "Today · \(hourText(Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)))" }
        return whenText(note.updatedAt)
    }
}
