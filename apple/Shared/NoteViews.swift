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
        Button(action: toggle) {
            HStack(alignment: .center, spacing: compact ? 9 : 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(checked ? Theme.cobalt : Theme.surface)
                    if checked {
                        Image(systemName: "checkmark").font(.system(size: compact ? 8.5 : 9, weight: .bold)).foregroundStyle(.white)
                    } else {
                        RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.strongLine, lineWidth: 1.4)
                    }
                }
                .frame(width: compact ? 14.5 : 15, height: compact ? 14.5 : 15)
                Text(text).font(.system(size: compact ? 14 : 14.5))
                    .foregroundStyle(checked ? Theme.ink3 : Theme.ink)
                    .strikethrough(checked, color: Theme.ink3)
                    .multilineTextAlignment(.leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
        .accessibilityValue(checked ? "checked" : "unchecked")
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
                .buttonStyle(.plain)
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

/// A note body: paragraphs with mention tokens, `##` headings and `- [ ]` checklists.
struct NoteBody: View {
    @Environment(NookModel.self) var model
    let note: Item
    var compact = false

    enum Block { case paragraph(String), heading(String), check(String, Bool, Int) }

    var blocks: [Block] {
        var out: [Block] = []
        let lines = note.body.components(separatedBy: "\n")
        var para: [String] = []
        func flush() { if !para.isEmpty { out.append(.paragraph(para.joined(separator: " "))); para = [] } }
        for (i, raw) in lines.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { flush() }
            else if line.hasPrefix("#") { flush(); out.append(.heading(line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces))) }
            else if line.hasPrefix("- [ ] ") || line.lowercased().hasPrefix("- [x] ") {
                flush(); out.append(.check(String(line.dropFirst(6)), !line.hasPrefix("- [ ]"), i))
            } else { para.append(line) }
        }
        flush()
        return out
    }

    var body: some View {
        let size: CGFloat = compact ? 14 : 14.5
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, block in
                switch block {
                case .paragraph(let text):
                    MentionFlow(text, size: size).padding(.bottom, compact ? 12 : 16)
                case .heading(let text):
                    Text(text).font(.system(size: compact ? 15 : 15.5, weight: .semibold)).tracking(-0.1).foregroundStyle(Theme.ink)
                        .padding(.top, i == 0 ? 0 : 4).padding(.bottom, 9)
                        .accessibilityAddTraits(.isHeader)
                case .check(let text, let on, let line):
                    ChecklistRow(text: text, checked: on, compact: compact) { toggle(line) }.padding(.bottom, 9)
                }
            }
        }
    }

    func toggle(_ index: Int) {
        var lines = note.body.components(separatedBy: "\n")
        guard lines.indices.contains(index) else { return }
        let l = lines[index]
        lines[index] = l.contains("- [ ]") ? l.replacingOccurrences(of: "- [ ]", with: "- [x]")
            : l.replacingOccurrences(of: "- [x]", with: "- [ ]").replacingOccurrences(of: "- [X]", with: "- [ ]")
        withAnimation(Motion.snappy) { model.updateBody(note.id, lines.joined(separator: "\n")) }
    }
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
            return !t.isEmpty && !t.hasPrefix("#") && !t.hasPrefix("- [")
        }
        return plainText(prose.joined(separator: " "))
    }

    func editedText(_ note: Item) -> String {
        let date = Date(timeIntervalSince1970: Double(note.updatedAt) / 1000)
        if Calendar.current.isDateInToday(date) { return "Today · \(hourText(Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)))" }
        return whenText(note.updatedAt)
    }
}
