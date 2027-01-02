import NookKit
import SwiftUI

struct NotesTab: View {
    @Environment(NookModel.self) var model
    @Environment(Router.self) var router
    @State var query = ""

    var body: some View {
        let all = model.snapshot.notes
        let q = query.trimmingCharacters(in: .whitespaces)
        let notes = q.isEmpty ? all : all.filter { $0.title.localizedCaseInsensitiveContains(q) || $0.body.localizedCaseInsensitiveContains(q) }
        NavigationStack(path: router.path(.notes)) {
            List {
                Section {
                    PhoneHeader(eyebrow: counted(all.count, "note"), title: "Notes") {
                        TagsButton(id: "notes.tags")
                        Button {
                            if let id = model.newNote() { router.open(id, edit: true) }
                        } label: {
                            Image(systemName: "square.and.pencil").font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.cobalt)
                                .frame(width: 36, height: 36)
                                .background(Theme.surface, in: Circle())
                                .overlay(Circle().strokeBorder(Theme.line, lineWidth: 0.75))
                                .frame(width: 44, height: 44).contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("New Note")
                        .accessibilityIdentifier("notes.new")
                    }
                    .bareRow(top: 4)
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.ink3)
                        TextField("Search notes & @mentions", text: $query).font(.system(size: 16)).foregroundStyle(Theme.ink)
                            .accessibilityIdentifier("notes.search")
                    }
                    .padding(.horizontal, 12).frame(height: 38)
                    .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .bareRow(top: 6, bottom: 2)
                }
                Section {
                    ForEach(notes) { note in
                        NavigationLink(value: ItemRoute(id: note.id)) { NoteListRow(note: note) }
                            .rowMenu(note)
                            .accessibilityIdentifier("note.\(note.title)")
                            .listRowBackground(Theme.surface)
                    }
                    if notes.isEmpty {
                        Text(all.isEmpty ? "No notes yet. Capture one from the Inbox." : "No notes match “\(q)”.")
                            .font(.subheadline).foregroundStyle(Theme.ink3).listRowBackground(Theme.surface)
                    }
                } header: {
                    GroupLabel(title: "Recently edited", count: notes.count, id: "notes")
                } footer: {
                    Text("No folders · Tags and @mentions connect items").font(.system(size: 12)).foregroundStyle(Theme.ink3)
                        .frame(maxWidth: .infinity).padding(.top, 8)
                }
            }
            .alcoveList()
            .toolbar(.hidden, for: .navigationBar)
            .itemDetailDestination()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notes")
    }
}

struct NoteListRow: View {
    @Environment(NookModel.self) var model
    let note: Item

    var body: some View {
        let backlinks = model.backlinks(note.id).count
        let mentions = model.mentions(in: note.body).count
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(note.title).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Spacer(minLength: 8)
                Text(listDate).font(.mono(12)).foregroundStyle(Theme.ink3)
            }
            Text(model.snippet(note)).font(.system(size: 13.5)).foregroundStyle(Theme.ink2).lineSpacing(2).lineLimit(2)
            if backlinks + mentions > 0 {
                HStack(spacing: 12) {
                    if backlinks > 0 {
                        Label(backlinks == 1 ? "1 backlink" : "\(backlinks) backlinks", systemImage: "link")
                            .labelStyle(TightLabel()).foregroundStyle(Theme.cobalt)
                    }
                    if mentions > 0 { Text(mentions == 1 ? "1 mention" : "\(mentions) mentions").foregroundStyle(Theme.ink3) }
                }
                .font(.system(size: 12, weight: .medium))
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 4)
    }

    var listDate: String {
        let date = Date(timeIntervalSince1970: Double(note.updatedAt) / 1000)
        let cal = Calendar.current
        if cal.isDateInToday(date) { return hourText(cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)) }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}

struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) { configuration.icon.font(.system(size: 10.5, weight: .semibold)); configuration.title }
    }
}

/// A note: read with mentions and checklists, or Edit for its title and markdown body (saved on Done).
struct NoteScreen: View {
    @Environment(NookModel.self) var model
    @Environment(Toaster.self) var toaster
    @Environment(\.dismiss) var dismiss
    let id: String
    var startEditing = false

    @State var editing = false
    @State var started = false
    @State var title = ""
    @State var text = ""
    @State var picker = MentionPicker()
    @State var selection: TextSelection?
    @FocusState var field: Field?

    enum Field { case title, body }

    var body: some View {
        let _ = model.snapshot.notes
        if let current = model.item(id), current.deletedAt == nil {
            content(current)
        } else {
            ContentUnavailableView("Deleted", systemImage: "trash").background(Theme.canvas)
        }
    }

    func content(_ current: Item) -> some View {
        let backlinks = model.backlinks(id)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("EDITED \(model.editedText(current).uppercased())").font(.mono(11, .semibold)).foregroundStyle(Theme.ink3).padding(.bottom, 4)
                if editing {
                    TextField("Title", text: $title, axis: .vertical)
                        .font(.system(size: 24, weight: .bold)).tracking(-0.4).foregroundStyle(Theme.ink).padding(.bottom, 10)
                        .focused($field, equals: .title)
                        .accessibilityIdentifier("note.edit.title")
                    TextField("Write, @mention, - [ ] check", text: $text, selection: $selection, axis: .vertical)
                        .font(.system(size: 15)).foregroundStyle(Theme.ink).lineSpacing(4)
                        .lineLimit(8...)
                        .focused($field, equals: .body)
                        .accessibilityIdentifier("note.edit.body")
                        .mentionPicker(picker, text: $text, selection: $selection, excluding: id)
                } else {
                    Text(current.title).font(.system(size: 24, weight: .bold)).tracking(-0.4).foregroundStyle(Theme.ink).padding(.bottom, 10)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("note.title")
                    if !current.tags.isEmpty {
                        FlowLayout(spacing: 6, lineSpacing: 6) { ForEach(current.tags, id: \.self) { TagChip(tag: $0) } }
                            .padding(.bottom, 12)
                    }
                    if current.body.isEmpty {
                        Text("Empty note. Tap Edit to write.").font(.system(size: 15)).foregroundStyle(Theme.ink3)
                            .accessibilityIdentifier("note.body")
                    } else {
                        NoteBody(note: current, compact: true).accessibilityIdentifier("note.body")
                    }
                }
                if !backlinks.isEmpty {
                    Rectangle().fill(Theme.line).frame(height: 1).padding(.top, 6).padding(.bottom, 14)
                    GroupLabel(title: "Mentioned in", count: backlinks.count, id: "note.backlinks").padding(.bottom, 10)
                    BacklinkList(backlinks: backlinks)
                }
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.surface)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !backlinks.isEmpty, !editing {
                    Label("\(backlinks.count)", systemImage: "link").labelStyle(TightLabel())
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.cobalt)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Theme.cobaltTint, in: Capsule())
                        .accessibilityLabel(counted(backlinks.count, "backlink"))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if editing {
                    Button("Done") { finish(current) }.fontWeight(.semibold).accessibilityIdentifier("note.done")
                } else {
                    Button("Edit") { begin(current) }.accessibilityIdentifier("note.edit")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if !editing {
                    Menu {
                        if let kind = current.moveKind {
                            Button(moveLabel(kind), systemImage: "books.vertical") {
                                dismiss()
                                model.move(id, to: kind)
                                toaster.show("Moved to Library")
                            }
                        }
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            dismiss()
                            model.delete(id)
                            toaster.showDeleted("Deleted", model: model)
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("More")
                    .accessibilityIdentifier("note.more")
                }
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            if startEditing { begin(current, focus: .title) }
        }
        .onDisappear { if editing, let item = model.item(id) { finish(item) } }
        .accessibilityIdentifier("noteScreen")
    }

    func begin(_ note: Item, focus: Field = .body) {
        title = note.title
        text = note.body
        withAnimation(Motion.snappy) { editing = true }
        Task { @MainActor in field = focus }
    }

    func finish(_ note: Item) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if (!t.isEmpty && t != note.title) || b != note.body { model.edit(id, title: t.isEmpty ? note.title : t, body: b) }
        field = nil
        withAnimation(Motion.snappy) { editing = false }
    }
}
