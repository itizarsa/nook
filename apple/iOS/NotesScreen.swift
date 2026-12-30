import NookKit
import SwiftUI

struct NotesTab: View {
    @Environment(NookModel.self) var model
    @State var query = ""

    var body: some View {
        let all = model.snapshot.notes
        let q = query.trimmingCharacters(in: .whitespaces)
        let notes = q.isEmpty ? all : all.filter { $0.title.localizedCaseInsensitiveContains(q) || $0.body.localizedCaseInsensitiveContains(q) }
        NavigationStack {
            List {
                Section {
                    PhoneHeader(eyebrow: counted(all.count, "note"), title: "Notes").bareRow(top: 4)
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
                        NavigationLink(value: note.id) { NoteListRow(note: note) }
                            .listRowBackground(Theme.surface)
                            .rowMenu(note)
                            .accessibilityIdentifier("note.\(note.title)")
                    }
                    if notes.isEmpty {
                        Text(all.isEmpty ? "No notes yet. Capture one from the Inbox." : "No notes match “\(q)”.")
                            .font(.subheadline).foregroundStyle(Theme.ink3).listRowBackground(Theme.surface)
                    }
                } header: {
                    GroupLabel(title: "Recently edited", count: notes.count, id: "notes")
                } footer: {
                    Text("No folders · Connect any item with @mentions").font(.system(size: 12)).foregroundStyle(Theme.ink3)
                        .frame(maxWidth: .infinity).padding(.top, 8)
                }
            }
            .alcoveList()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { id in
                if let note = all.first(where: { $0.id == id }) { NoteScreen(note: note) }
            }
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

struct NoteScreen: View {
    @Environment(NookModel.self) var model
    @Environment(Toaster.self) var toaster
    @Environment(\.dismiss) var dismiss
    let note: Item

    var body: some View {
        let current = model.snapshot.notes.first { $0.id == note.id } ?? note
        let backlinks = model.backlinks(note.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("EDITED \(model.editedText(current).uppercased())").font(.mono(11, .semibold)).foregroundStyle(Theme.ink3).padding(.bottom, 4)
                Text(current.title).font(.system(size: 24, weight: .bold)).tracking(-0.4).foregroundStyle(Theme.ink).padding(.bottom, 10)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("note.title")
                NoteBody(note: current, compact: true).accessibilityIdentifier("note.body")
                if !backlinks.isEmpty {
                    Rectangle().fill(Theme.line).frame(height: 1).padding(.top, 6).padding(.bottom, 14)
                    GroupLabel(title: "Mentioned in", count: backlinks.count, id: "note.backlinks").padding(.bottom, 10)
                    VStack(spacing: 8) {
                        ForEach(backlinks) { from in
                            BacklinkCard(title: from.mentionTitle, subtitle: model.backlinkSubtitle(from), kind: MentionKind(from), compact: true, id: from.id)
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.surface)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !backlinks.isEmpty {
                    Label("\(backlinks.count)", systemImage: "link").labelStyle(TightLabel())
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.cobalt)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Theme.cobaltTint, in: Capsule())
                        .accessibilityLabel(counted(backlinks.count, "backlink"))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let kind = current.moveKind {
                    Menu {
                        Button(moveLabel(kind), systemImage: "books.vertical") {
                            dismiss()
                            model.move(note.id, to: kind)
                            toaster.show("Moved to Library")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("More")
                    .accessibilityIdentifier("note.more")
                }
            }
        }
    }
}
