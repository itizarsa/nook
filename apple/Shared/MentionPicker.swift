import NookKit
import SwiftUI

/// The `@query` typed in a body editor and the items it matches. Each editor owns one and attaches it with
/// `.mentionPicker(_:text:selection:)`, which shows `MentionSuggestions` under the editor.
@MainActor @Observable final class MentionPicker {
    private(set) var results: [Item] = []
    var highlighted = 0
    private var query: Mentions.Query?
    /// The `@` dismissed with esc (or a space with no match), so it stays closed until that query ends.
    private var dismissedOffset: Int?

    var isShown: Bool { !results.isEmpty }

    func update(_ text: String, cursor: String.Index?, model: NookModel, excluding id: String?) {
        guard let q = Mentions.query(in: text, cursor: cursor) else { dismissedOffset = nil; close(); return }
        guard q.offset != dismissedOffset else { close(); return }
        // Not in posts' own text: common words would match there, and the list would stay open while you write on.
        let found = model.search(q.text, limit: 9, sourceText: false).filter { $0.id != id }.prefix(8)
        query = q
        if found.map(\.id) != results.map(\.id) { highlighted = 0 }
        results = Array(found)
        // A space typed after nothing matched means the user is writing on, not mentioning.
        if results.isEmpty, q.text.last == " " { dismissedOffset = q.offset }
    }

    func move(_ by: Int) {
        guard isShown else { return }
        highlighted = (highlighted + by + results.count) % results.count
    }

    func dismiss() {
        dismissedOffset = query?.offset
        close()
    }

    /// Replaces the query with `item`'s token; returns the cursor after it.
    func pick(_ item: Item, in text: inout String) -> String.Index? {
        guard let query, query.range.upperBound <= text.endIndex else { return nil }
        let cursor = Mentions.insert(title: item.mentionTitle, id: item.id, replacing: query, in: &text)
        close()
        return cursor
    }

    private func close() {
        query = nil
        results = []
        highlighted = 0
    }
}

/// The items an `@query` matches: kind glyph and title, newest first.
struct MentionSuggestions: View {
    let picker: MentionPicker
    let pick: (Item) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(picker.results.enumerated()), id: \.element.id) { i, item in
                let kind = MentionKind(item)
                Button { pick(item) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: kind.icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(kind.color)
                            .frame(width: 22, height: 22)
                            .background(kind.fill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        Text(item.mentionTitle).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(item.kind.rawValue.capitalized).font(.system(size: 11)).foregroundStyle(Theme.ink3)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(i == picker.highlighted ? Theme.subtle : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).clickable()
                .accessibilityLabel("Mention \(item.mentionTitle)")
                .accessibilityIdentifier("mention.\(item.mentionTitle)")
            }
        }
        .padding(4)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mention.suggestions")
    }
}

extension View {
    /// Shows `MentionSuggestions` under a body editor while an `@query` is typed. ↑↓ move, ↵ or Tab pick, esc closes.
    /// On the Mac esc is the editor's own `onExitCommand`, which should call `picker.dismiss()` first.
    func mentionPicker(_ picker: MentionPicker, text: Binding<String>, selection: Binding<TextSelection?>, excluding id: String? = nil) -> some View {
        modifier(MentionPickerModifier(picker: picker, text: text, selection: selection, excluding: id))
    }
}

private struct MentionPickerModifier: ViewModifier {
    @Environment(NookModel.self) var model
    let picker: MentionPicker
    @Binding var text: String
    @Binding var selection: TextSelection?
    let excluding: String?

    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            content
                .onChange(of: text) { refresh() }
                .onChange(of: selection) { refresh() }
                .onKeyPress(.upArrow) { key { picker.move(-1) } }
                .onKeyPress(.downArrow) { key { picker.move(1) } }
                .onKeyPress(.return) { key { choose() } }
                .onKeyPress(.tab) { key { choose() } }
            #if os(iOS)
                .onKeyPress(.escape) { key { picker.dismiss() } }
            #endif
            if picker.isShown {
                MentionSuggestions(picker: picker) { choose($0) }
            }
        }
    }

    func key(_ action: () -> Void) -> KeyPress.Result {
        guard picker.isShown else { return .ignored }
        action()
        return .handled
    }

    var cursor: String.Index? {
        guard case .selection(let range)? = selection?.indices else { return nil }
        return range.upperBound
    }

    func refresh() { picker.update(text, cursor: cursor, model: model, excluding: excluding) }

    func choose(_ item: Item? = nil) {
        guard let item = item ?? picker.results[safe: picker.highlighted] else { return }
        var t = text
        guard let at = picker.pick(item, in: &t) else { return }
        text = t
        selection = TextSelection(insertionPoint: at)
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
