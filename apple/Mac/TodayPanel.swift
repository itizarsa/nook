import AVKit
import NookKit
import QuickLook
import SwiftUI

/// The Inbox's inspector: week strip, today's blocks, day note.
struct TodayPanel: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Calendar.current.isDateInToday(model.selectedDate) ? "Today" : model.selectedDate.formatted(.dateTime.weekday(.wide)))
                        .font(.system(size: 14.5, weight: .semibold)).foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("\(counted(model.blocksLeft, "block")) left").font(.mono(11.5)).foregroundStyle(Theme.ink3)
                        .accessibilityIdentifier("today.left")
                }
                .padding(.bottom, 12)
                WeekStrip().padding(.bottom, 14)
                Timeline(hourHeight: 38, compact: true) { open($0) }.padding(.bottom, 14)
                Rectangle().fill(Theme.line).frame(height: 1).padding(.bottom, 12)
                Text("DAY NOTE").font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.ink3).padding(.bottom, 7)
                DayNoteBody(size: 12.5)
            }
            .padding(18)
        }
        .accessibilityIdentifier("today-panel")
    }

    func open(_ item: Item) {
        withAnimation(Motion.snappy) { ui.selection = item.id }
    }
}

struct DayNoteBody: View {
    @Environment(NookModel.self) var model
    var size: CGFloat
    var body: some View {
        if let note = model.snapshot.dayNote {
            MentionFlow(note.body, size: size)
        } else {
            Text("Nothing written for this day.").font(.system(size: size)).foregroundStyle(Theme.ink3)
        }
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
                .buttonStyle(.plain)
                .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month()))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// An Inbox item's detail, in place of the Today panel.
/// The selected item, in the Inbox's inspector or beside the Library: a task with its block and quadrant, or a
/// link (site, Open), image (Quick Look viewer), video (player) or text (in full). Any item can be edited
/// (title, note), moved out of the Inbox and deleted from the ⋯ menu, as on iPhone.
struct DetailPanel: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item

    @State var editing = false
    @State var confirmDelete = false
    @State var file: URL?
    @State var image: NSImage?
    @State var player: AVPlayer?
    @State var loaded = false
    @State var preview: URL?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button { close() } label: {
                        Label(ui.screen == .inbox ? "Today" : "Close", systemImage: "chevron.left")
                            .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink3)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("detail.back")
                    Spacer()
                    Menu {
                        Button("Edit…", systemImage: "pencil") { editing = true }
                        if item.inboxAt != nil {
                            Button("Move out of Inbox", systemImage: "tray.and.arrow.up") { moveOut() }
                        }
                        Divider()
                        Button("Delete…", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink3)
                    }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("More")
                    .accessibilityIdentifier("detail.more")
                }

                if item.kind == .image || item.kind == .video { media }
                HStack(alignment: .top, spacing: 10) {
                    if item.kind == .task { TaskCheck(item: item, size: 18) { model.toggleDone(item) }.padding(.top, 2) }
                    Text(item.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("detail.title")
                }
                HStack(spacing: 6) {
                    if let b = model.block(for: item), let q = item.quadrant {
                        TimeChip(text: "\(hourText(b.startMin))–\(hourText(b.endMin))", quadrant: q)
                    }
                    if item.kind != .task { TagChip(text: item.kind.rawValue.capitalized) }
                    ForEach(item.tags, id: \.self) { TagChip(text: "#\($0)") }
                }
                if item.kind == .link, let url = item.url { linkActions(url) }
                if item.kind == .text {
                    Text(item.body).font(.system(size: 14)).foregroundStyle(Theme.ink).lineSpacing(4)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line))
                        .accessibilityIdentifier("detail.text")
                } else if !item.body.isEmpty {
                    Text(mentionText(item.body)).font(.system(size: 13.5)).foregroundStyle(Theme.ink2).lineSpacing(4).textSelection(.enabled)
                        .accessibilityIdentifier("detail.note")
                }
                if item.kind == .task {
                    QuadrantPicker(item: item).padding(.top, 4)
                } else if item.inboxAt != nil {
                    Button { moveOut() } label: {
                        Label("Move out of Inbox", systemImage: "tray.and.arrow.up")
                            .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink2)
                            .padding(.horizontal, 11).frame(height: 28)
                            .background(Theme.subtle, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("detail.file")
                }
                let backlinks = model.backlinks(item.id)
                if !backlinks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("MENTIONED IN").font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.ink3)
                        ForEach(backlinks) { from in
                            LinkedCard(title: from.day.map { "Day note · \($0)" } ?? from.title, sub: plainText(from.body), icon: "doc.text", color: Theme.ink2)
                        }
                    }
                    .padding(.top, 14)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("detail-panel")
        .confirmationDialog("Delete “\(item.title)”?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                let id = item.id
                close()
                model.delete(id)
                ui.toast("Deleted")
            }
            .accessibilityIdentifier("detail.delete.confirm")
        }
        .sheet(isPresented: $editing) { EditItemSheet(item: item) }
        .quickLookPreview($preview)
        .task(id: item.id) { await loadMedia() }
    }

    func close() { withAnimation(Motion.snappy) { ui.selection = nil } }

    func moveOut() {
        model.file(item.id)
        ui.toast("Moved out of Inbox")
    }

    func linkActions(_ url: String) -> some View {
        let link = URL(string: url)
        return VStack(alignment: .leading, spacing: 10) {
            LinkPreview(item: item)
            Label(item.meta["siteName"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? link?.host() ?? url, systemImage: "link")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.cobalt).lineLimit(1)
                .accessibilityIdentifier("detail.site")
            Button { if let link { openExternally(link) } } label: {
                Label("Open in Browser", systemImage: "safari").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).frame(height: 28)
                    .background(Theme.cobalt, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(link == nil)
            .accessibilityIdentifier("detail.open")
        }
    }

    @ViewBuilder var media: some View {
        let ratio = mediaRatio
        Group {
            if item.kind == .image, let image {
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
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

/// Title and note (for a text item, the text).
struct EditItemSheet: View {
    @Environment(NookModel.self) var model
    @Environment(\.dismiss) var dismiss
    let item: Item
    @State var title = ""
    @State var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
            TextField("Title", text: $title, axis: .vertical).lineLimit(1...4)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("detail.edit.title")
            Text(item.kind == .text ? "Text" : "Note").font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.ink3)
            TextEditor(text: $note).font(.system(size: 13))
                .frame(minHeight: 140)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
                .accessibilityIdentifier("detail.edit.note")
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    model.edit(item.id, title: title, body: note.trimmingCharacters(in: .whitespacesAndNewlines))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("detail.edit.save")
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear { title = item.title; note = item.body }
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
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("detail.quadrant.\(q.rawValue)")
            }
        }
    }
}

struct LinkedCard: View {
    let title: String
    let sub: String
    let icon: String
    let color: Color
    var body: some View {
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
    }
}
