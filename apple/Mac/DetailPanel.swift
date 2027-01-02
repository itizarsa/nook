import NookKit
import SwiftUI

/// The selected day's note, edited on click. Type @ in it to link an item.
struct DayNoteBody: View {
    @Environment(NookModel.self) var model
    var size: CGFloat
    var body: some View {
        let text = model.snapshot.dayNote?.body ?? ""
        ClickToEdit(text: text, placeholder: "Write a note for this day", size: size, itemID: model.snapshot.dayNote?.id, save: { model.setDayNote($0) }) {
            MentionFlow(text, size: size)
        }
        .id(dayString(model.selectedDate))
        .accessibilityIdentifier("day-note")
    }
}

/// Compact Mon–Sun cells; the selected day in cobalt.
struct WeekStrip: View {
    @Environment(NookModel.self) var model
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Namespace var ns

    var body: some View {
        let busy = model.snapshot.busyDates
        HStack(spacing: 4) {
            ForEach(model.weekDates, id: \.self) { date in
                let on = Calendar.current.isDate(date, inSameDayAs: model.selectedDate)
                Button { withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { model.selectedDate = date } } label: {
                    DayCell(date: date, selected: on, busy: busy.contains(dayString(date)))
                        .background {
                            if on { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.cobaltFill).matchedGeometryEffect(id: "day", in: ns) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).clickable()
                .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month()))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("day.\(dayString(date))")
            }
        }
    }
}

/// An item's detail, in the peek sheet or as a full page, always in one order: title, where it came from, tags, note,
/// then what it holds. The title and note edit in place. The caller scrolls and pads it; images and videos have their
/// own layout (`MediaDetail`).
struct DetailPanel: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                if item.kind == .task { TaskCheck(item: item, size: 20) { model.toggleDone(item) }.padding(.top, 3) }
                EditableTitle(item: item).id(item.id)
                    .accessibilityIdentifier("detail.title")
            }
            if item.kind == .task { task } else { saved }
            Backlinks(item: item)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("detail-panel")
        .onChange(of: item.id, initial: true) { if ui.editingURL != item.id { ui.editingURL = nil } }
    }

    @ViewBuilder var saved: some View {
        if let url = item.url {
            Group {
                if ui.editingURL == item.id { URLField(item: item, url: url) } else { SourceRow(item: item, url: url) }
            }
            .frame(minHeight: 28).padding(.top, 10)
        }
        VStack(alignment: .leading, spacing: 8) {
            field("Tags") { SuggestedTags(item: item) }
            field("Note") { ItemNote(item: item) }
        }
        .padding(.top, 14)
        if item.kind == .link { SourceCard(item: item).padding(.top, 18) }
    }

    /// A label in a fixed column, so tags and notes line up under each other.
    func field<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Text(label).font(.system(size: 12.5)).foregroundStyle(Theme.ink3)
                .frame(width: 52, height: 24, alignment: .leading)
            content().frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
        }
    }

    var task: some View {
        VStack(alignment: .leading, spacing: 12) {
            TagEditor(item: item).id(item.id)
            ItemNote(item: item)
            QuadrantPicker(item: item)
            ScheduleRow(item: item)
        }
        .padding(.top, 10)
        // Lines up with the title, past the checkbox.
        .padding(.leading, 30)
    }
}

/// The owner's note on an item, edited on click.
struct ItemNote: View {
    @Environment(NookModel.self) var model
    let item: Item

    var body: some View {
        ClickToEdit(text: item.linkNote, placeholder: "Add a note", size: 13.5, itemID: item.id,
                    save: { model.edit(item.id, title: item.title, body: $0) }) {
            Text(mentionText(item.linkNote)).font(.system(size: 13.5)).foregroundStyle(Theme.ink).lineSpacing(4)
        }
        .padding(.top, 1.5)
        .id(item.id)
        .accessibilityIdentifier("detail.note")
    }
}

/// The notes and tasks that mention an item, under its detail.
struct Backlinks: View {
    @Environment(NookModel.self) var model
    let item: Item

    var body: some View {
        let backlinks = model.backlinks(item.id)
        if !backlinks.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("MENTIONED IN").font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.ink3)
                ForEach(backlinks) { from in
                    LinkedCard(title: from.day.map { "Day note · \($0)" } ?? from.title, sub: plainText(from.body), icon: "doc.text", color: Theme.ink2, id: from.id)
                }
            }
            .padding(.top, 14)
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
            .padding(.top, 20)
        }
    }
}

/// Where a link came from: its favicon, its address (opens it), copy, and Open in browser at the trailing edge.
struct SourceRow: View {
    @Environment(UIState.self) var ui
    let item: Item
    let url: String

    var body: some View {
        let link = URL(string: url)
        HStack(spacing: 8) {
            SourceMark(item: item, source: RowMeta(item).source, size: 16)
            Button { if let link { openExternally(link) } } label: {
                Text(Address.short(url)).font(.system(size: 13)).foregroundStyle(Theme.cobalt)
                    .lineLimit(1).truncationMode(.middle).contentShape(Rectangle())
            }
            .buttonStyle(.plain).clickable()
            .disabled(link == nil)
            .help(url)
            .accessibilityIdentifier("detail.url")
            IconButton(icon: "doc.on.doc", help: "Copy link", id: "detail.copy") { copyToPasteboard(url, ui: ui) }
            Spacer(minLength: 8)
            Button { if let link { openExternally(link) } } label: {
                HStack(spacing: 7) {
                    Text("Open in browser")
                    Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                }
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink)
                .padding(.horizontal, 11).frame(height: 28)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.strongLine, lineWidth: 1))
                .contentShape(Rectangle())
                .fixedSize()
            }
            .buttonStyle(.plain).clickable()
            .disabled(link == nil)
            .help("Open in browser (⌘O)")
            .accessibilityIdentifier("detail.open")
        }
    }
}

/// `TagEditor` with, on the Inbox, up to three of the owner's tags the on-device model thinks fit. Never applied on
/// its own; none show where the model isn't available.
struct SuggestedTags: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item
    @State var suggested: [String] = []

    var body: some View {
        TagEditor(item: item, suggested: suggested).id(item.id)
            .task(id: item.id) {
                suggested = []
                let tags = model.snapshot.tags.map(\.name)
                guard ui.screen == .inbox, !tags.isEmpty else { return }
                let text = [item.title, item.body, item.host ?? "", String((item.sourceText ?? "").prefix(1500))].filter { !$0.isEmpty }.joined(separator: "\n\n")
                let found = await AutoTitle.name(text, allowed: tags)?.tags ?? []
                withAnimation(Motion.snappy) { suggested = found }
            }
    }
}

/// Four glyph buttons that move a task between quadrants.
struct QuadrantPicker: View {
    @Environment(NookModel.self) var model
    let item: Item
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Quadrant.allCases, id: \.self) { q in
                let on = item.quadrant == q
                Button { withAnimation(Motion.land) { model.setQuadrant(item.id, q) } } label: {
                    HStack(spacing: 5) {
                        QuadrantGlyph(quadrant: q, size: 11)
                        Text(q.name).font(.system(size: 12, weight: on ? .semibold : .medium)).foregroundStyle(on ? Theme.q(q) : Theme.ink2)
                    }
                    .padding(.horizontal, 9).frame(height: 26)
                    .background(on ? Theme.qTint(q) : Theme.surface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(on ? Theme.q(q).opacity(0.4) : Theme.line, lineWidth: 0.75))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).clickable()
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("detail.quadrant.\(q.rawValue)")
            }
        }
    }
}

/// A backlink in the detail panel. With `id` it opens `nook://item/<id>`, routed like an @mention.
struct LinkedCard: View {
    @Environment(\.openURL) var openURL
    let title: String
    let sub: String
    let icon: String
    let color: Color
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
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(color)
                .frame(width: 28, height: 28).background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                Text(sub).font(.system(size: 11.5)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(Theme.ink3)
        }
        .padding(10)
        .background(Theme.inspector, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

/// The link's URL, edited in place: ↵ saves, esc leaves it.
struct URLField: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item
    @State var text: String
    @FocusState var focused: Bool

    init(item: Item, url: String) {
        self.item = item
        _text = State(initialValue: url)
    }

    var body: some View {
        TextField("URL", text: $text)
            .textFieldStyle(.roundedBorder).font(.system(size: 12.5))
            .focused($focused)
            .onSubmit {
                model.setURL(item.id, text.trimmingCharacters(in: .whitespaces))
                ui.editingURL = nil
                ui.toast("Link updated")
            }
            .onExitCommand { ui.editingURL = nil }
            .onAppear { focused = true }
            .accessibilityIdentifier("detail.url.field")
    }
}

@MainActor func copyToPasteboard(_ s: String, ui: UIState) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(s, forType: .string)
    ui.toast("Copied")
}

/// The actions every item has, in the peek's bar and a full page's top bar: move out of the Inbox, delete, and the
/// rarer ones behind ⋯. Link actions sit by the link.
struct ItemActions: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item
    @State var anchor = ScreenAnchor.Holder()

    var body: some View {
        HStack(spacing: 2) {
            // Only where the Inbox is being sorted; elsewhere it's in the menu, so the bar holds still.
            if item.canMoveOut, ui.screen == .inbox {
                IconButton(icon: "archivebox", help: "Move out of Inbox (E)", id: "detail.file") { ui.moveOut([item.id], model: model) }
            }
            IconButton(icon: "trash", help: "Delete (⌫)", id: "detail.delete") {
                withAnimation(Motion.snappy) { ui.delete(item.id, model: model) }
            }
            IconButton(icon: "ellipsis", help: "More", id: "detail.more") {
                MenuPanel.shared.show(moreMenuSections(item, model: model, ui: ui), under: anchor)
            }
            .background(ScreenAnchor(holder: anchor))
        }
    }
}

@MainActor func moreMenuSections(_ item: Item, model: NookModel, ui: UIState) -> [[MenuEntry]] {
    var link: [MenuEntry] = []
    if item.kind == .link {
        link.append(MenuEntry(title: "Edit URL", icon: "pencil") { ui.editingURL = item.id })
        link.append(MenuEntry(title: "Refresh preview", icon: "arrow.clockwise") {
            model.refreshPreview(item.id)
            ui.toast("Refreshing preview")
        })
    }
    var own = [MenuEntry(title: "Copy text", icon: "doc.on.doc") { copyToPasteboard(item.copyText, ui: ui) }]
    if let kind = item.moveKind {
        own.append(MenuEntry(title: moveLabel(kind), icon: kind == .note ? "doc.text" : "books.vertical") { ui.move(item.id, to: kind, model: model) })
    }
    if item.canMoveOut, ui.screen != .inbox {
        own.append(MenuEntry(title: "Move out of Inbox", icon: "archivebox") { ui.moveOut([item.id], model: model) })
    }
    return [link, own]
}
