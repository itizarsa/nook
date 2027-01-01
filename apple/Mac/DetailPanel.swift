import AVKit
import NookKit
import QuickLook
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
                            if on { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.cobalt).matchedGeometryEffect(id: "day", in: ns) }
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

/// An item's detail, in the peek sheet or as a full page: a task with its block and quadrant, or a link (site,
/// Open), image (Quick Look viewer) or video (player). The title edits in place, the note on click. The caller
/// scrolls and pads it.
struct DetailPanel: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item

    @State var file: URL?
    @State var image: NSImage?
    @State var player: AVPlayer?
    @State var loaded = false
    @State var preview: URL?

    var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                if item.kind == .image || item.kind == .video { media }
                HStack(alignment: .top, spacing: 10) {
                    if item.kind == .task { TaskCheck(item: item, size: 18) { model.toggleDone(item) }.padding(.top, 2) }
                    EditableTitle(item: item).id(item.id)
                        .accessibilityIdentifier("detail.title")
                    Button { delete() } label: {
                        Image(systemName: "trash").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink3)
                            .frame(width: 24, height: 24).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).clickable()
                    .help("Delete")
                    .accessibilityLabel("Delete")
                    .accessibilityIdentifier("detail.delete")
                }
                VStack(alignment: .leading, spacing: 12) {
                if hasMeta {
                HStack(spacing: 6) {
                    if let b = model.block(for: item), let q = item.quadrant {
                        TimeChip(text: "\(hourText(b.startMin))–\(hourText(b.endMin))", quadrant: q)
                    }
                    // The kind as a quiet label, not a chip, so it doesn't read as a tag.
                    if item.kind != .task {
                        Label(item.kind.rawValue.capitalized, systemImage: Theme.symbol(item.kind))
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink3).labelStyle(.titleAndIcon)
                    }
                }
                }
                TagEditor(item: item).id(item.id)
                if item.kind == .link, let url = item.url { linkBody(url) }
                ClickToEdit(text: item.linkNote, placeholder: item.kind == .text ? "Add text" : "Add a note",
                            size: item.kind == .text ? 14 : 13.5, itemID: item.id, save: { model.edit(item.id, title: item.title, body: $0) }) {
                    Text(mentionText(item.linkNote)).font(.system(size: item.kind == .text ? 14 : 13.5))
                        .foregroundStyle(item.kind == .text ? Theme.ink : Theme.ink2).lineSpacing(4)
                }
                .id(item.id)
                .accessibilityIdentifier(item.kind == .text ? "detail.text" : "detail.note")
                if item.kind == .task {
                    Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, 2)
                    field("Quadrant") { QuadrantPicker(item: item) }
                    field("Schedule") { ScheduleRow(item: item) }
                }
                }
                // A task's rows line up with its title, past the checkbox.
                .padding(.leading, item.kind == .task ? 28 : 0)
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
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("detail-panel")
        .quickLookPreview($preview)
        .task(id: item.id) { await loadMedia() }
    }

    /// No confirmation: the toast's Undo (or ⌘Z) brings it back. Closes the peek or page it was open in.
    var hasMeta: Bool { item.kind != .task || model.block(for: item) != nil }

    /// A labelled row of a task's controls.
    func field<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink3)
                .frame(width: 64, alignment: .leading)
            content()
        }
        .frame(minHeight: 28)
    }

    func delete() {
        let id = item.id
        withAnimation(Motion.snappy) { ui.delete(id, model: model) }
    }

    /// The preview and, while Edit URL is on, the URL field. Open, copy, edit and refresh are in the bar above.
    func linkBody(_ url: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if ui.editingURL == item.id {
                URLField(item: item, url: url)
            }
            LinkPreview(item: item)
        }
    }

    @ViewBuilder var media: some View {
        let ratio = mediaRatio
        Group {
            if item.kind == .image, let image {
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .clickable()
                    .onTapGesture { preview = file }
                    .help("Open in a viewer (Space)")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("Open image")
                    .accessibilityIdentifier("detail.image")
            } else if item.kind == .video, let player {
                VideoPlayer(player: player).aspectRatio(ratio ?? 16 / 9, contentMode: .fit)
                    .accessibilityIdentifier("detail.video")
            } else {
                ZStack {
                    if item.kind == .image { WhiteboardThumb().padding(18) } else { VideoThumb() }
                    if !loaded {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Not downloaded yet").font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.ink3)
                            .padding(.horizontal, 9).padding(.vertical, 4).background(Theme.surface, in: Capsule())
                            .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 10)
                    }
                }
                .frame(height: 180)
                .accessibilityIdentifier("detail.media.placeholder")
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.75))
    }

    var mediaRatio: CGFloat? {
        guard let w = item.meta["width"]?.numberValue, let h = item.meta["height"]?.numberValue, w > 0, h > 0 else { return nil }
        return w / h
    }

    func loadMedia() async {
        file = nil; image = nil; player = nil; loaded = false
        if ui.editingURL != item.id { ui.editingURL = nil }
        guard item.kind == .image || item.kind == .video else { loaded = true; return }
        defer { loaded = true }
        guard let src = await model.mediaFile(for: item) else { return }
        let typed = typedMediaFile(src, mime: item.meta["mime"]?.stringValue, title: item.title)
        file = typed
        if item.kind == .image {
            // Read off the main actor; NSImage is built here since older SDKs don't mark it Sendable.
            let data = await Task.detached { try? Data(contentsOf: typed) }.value
            image = data.flatMap(NSImage.init(data:))
        } else {
            player = AVPlayer(url: typed)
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

/// Open in browser, copy, edit URL and refresh preview for a link, as compact glyph buttons for the peek's bar and
/// a full page's top bar.
struct LinkActions: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item

    var body: some View {
        let url = item.url.flatMap(URL.init(string:))
        HStack(spacing: 2) {
            IconButton(icon: "safari", help: "Open in Browser (⌘O)", id: "detail.open") { if let url { openExternally(url) } }
                .disabled(url == nil)
            IconButton(icon: "link", help: "Copy Link", id: "detail.copy") { if let url { copyToPasteboard(url.absoluteString, ui: ui) } }
                .disabled(url == nil)
            IconButton(icon: "pencil", help: "Edit URL", id: "detail.url.edit") {
                ui.editingURL = ui.editingURL == item.id ? nil : item.id
            }
            IconButton(icon: "arrow.clockwise", help: "Refresh preview", id: "detail.preview.refresh") {
                model.refreshPreview(item.id)
                ui.toast("Refreshing preview")
            }
        }
    }
}

extension Item {
    /// A link's site: its page's name, else the host.
    var siteName: String? {
        if let name = meta["siteName"]?.stringValue, !name.isEmpty { return name }
        return url.flatMap(URL.init(string:))?.host()
    }
}

@MainActor func copyToPasteboard(_ s: String, ui: UIState) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(s, forType: .string)
    ui.toast("Copied")
}

/// Files a saved item out of the Inbox, in the peek's bar and a full page's top bar.
struct MoveOutButton: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item

    var body: some View {
        if item.canMoveOut {
            IconButton(icon: "tray.and.arrow.up", help: "Move out of Inbox", id: "detail.file") {
                model.file(item.id)
                ui.toast("Moved out of Inbox")
            }
        }
    }
}
