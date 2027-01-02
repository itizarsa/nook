import NookKit
import SwiftUI

/// A pushed task, as the Mac's peek shows it: tick, title and note (edited in place, saved when focus leaves), the strip
/// with its quadrant, schedule, tags and checklist right under the note, and what mentions it.
struct TaskDetailScreen: View {
    @Environment(NookModel.self) var model
    @Environment(Toaster.self) var toaster
    @Environment(Router.self) var router
    @Environment(\.dismiss) var dismiss
    let id: String

    @State var title = ""
    @State var note = ""
    @State var picker = MentionPicker()
    @State var selection: TextSelection?
    @State var loaded = false
    /// The note is a field rather than rendered text.
    @State var writing = false
    @FocusState var field: Field?

    enum Field { case title, note }

    var body: some View {
        // Reading the snapshot re-renders this screen after every write or sync.
        let _ = model.snapshot.matrix
        let _ = model.snapshot.scheduled
        if let item = model.item(id), item.deletedAt == nil {
            content(item)
        } else {
            ContentUnavailableView("Deleted", systemImage: "trash").background(Theme.canvas)
        }
    }

    func content(_ item: Item) -> some View {
        let backlinks = model.backlinks(item.id)
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    TaskCheck(item: item, size: 22) { model.toggleDone(item) }.padding(.top, 4)
                    TextField("Title", text: $title, axis: .vertical)
                        .font(.system(size: 24, weight: .bold)).tracking(-0.4)
                        .foregroundStyle(item.isDone ? Theme.ink3 : Theme.ink)
                        .focused($field, equals: .title)
                        .submitLabel(.done)
                        .onSubmit { field = nil }
                        .accessibilityIdentifier("detail.title")
                }
                noteView(item)
                PhoneTaskStrip(item: item) {
                    note = NoteMarkdown.addingCheck(note)
                    selection = TextSelection(insertionPoint: note.endIndex)
                    write()
                }
                // A rendered note ends in space of its own.
                .padding(.top, note.isEmpty ? 8 : 0)
                if !backlinks.isEmpty {
                    Rectangle().fill(Theme.line).frame(height: 1).padding(.top, 4)
                    GroupLabel(title: "Mentioned in", count: backlinks.count, id: "detail.backlinks")
                    BacklinkList(backlinks: backlinks)
                }
            }
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.surface)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if field != nil {
                    Button("Done") { field = nil }.fontWeight(.semibold).accessibilityIdentifier("detail.done")
                }
                Menu {
                    Button("Copy Text", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = item.body.isEmpty ? item.title : "\(item.title)\n\n\(item.body)"
                        toaster.show("Copied")
                    }
                    if item.inboxAt != nil {
                        Button("Move out of Inbox", systemImage: "archivebox") { model.file(item.id); toaster.show("Moved out of Inbox") }
                    }
                    // No confirmation: the toast's Undo brings it back.
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        dismiss()
                        model.delete(item.id)
                        toaster.showDeleted("Deleted", model: model)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("More")
                .accessibilityIdentifier("detail.more")
            }
        }
        .onAppear {
            guard !loaded else { return }
            title = item.title
            note = item.body
            loaded = true
        }
        // Saves when focus leaves a field, and when the screen goes.
        .onChange(of: field) { old, new in
            if old != nil { save() }
            if new != .note, old == .note { writing = false }
        }
        // A tick in the rendered note, or a sync, changes the body under the field.
        .onChange(of: item.body) { if !writing { note = item.body } }
        .onDisappear { save() }
        // One element for the screen, so its parts keep their own identifiers.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("taskDetail")
    }

    /// Rendered with working checkboxes until it's tapped.
    @ViewBuilder func noteView(_ item: Item) -> some View {
        if writing {
            TextField("Add a note", text: $note, selection: $selection, axis: .vertical)
                .font(.system(size: 15)).foregroundStyle(Theme.ink).lineSpacing(4)
                .focused($field, equals: .note)
                .accessibilityIdentifier("detail.note")
                .onChange(of: note) { old, new in continueList(old, new) }
                .mentionPicker(picker, text: $note, selection: $selection, excluding: item.id)
        } else {
            Group {
                if note.isEmpty {
                    Text("Add a note").font(.system(size: 15)).foregroundStyle(Theme.ink3)
                } else {
                    NoteBody(note: item, cards: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { write() }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(note.isEmpty ? .isButton : [])
            .accessibilityIdentifier("detail.note")
        }
    }

    func write() {
        writing = true
        Task { @MainActor in field = .note }
    }

    /// Return in a list starts the next item, or ends the list on an empty one.
    func continueList(_ old: String, _ new: String) {
        guard let at = NoteMarkdown.typedNewline(from: old, to: new), let next = NoteMarkdown.continueList(old, at: at) else { return }
        note = next.body
        selection = TextSelection(insertionPoint: note.index(note.startIndex, offsetBy: next.caret))
    }

    func save() {
        guard loaded, let item = model.item(id), item.deletedAt == nil else { return }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        // A checklist item left empty isn't worth keeping.
        let n = (note.hasSuffix("- [ ] ") ? String(note.dropLast(6)) : note).trimmingCharacters(in: .whitespacesAndNewlines)
        if n != note, field != .note { note = n }
        guard !t.isEmpty else { title = item.title; return }
        if t != item.title || n != item.body { model.edit(item.id, title: t, body: n) }
    }
}

/// The task's quadrant, schedule, tags and checklist in one strip, as on the Mac. What's set is a filled chip. Chips
/// wrap, so nothing set is out of sight.
struct PhoneTaskStrip: View {
    @Environment(NookModel.self) var model
    @Environment(Router.self) var router
    @Environment(Toaster.self) var toaster
    let item: Item
    let addCheck: () -> Void
    @State var picking = false

    var body: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            quadrant
            schedule
            TagChips(item: item, size: 14, chipHeight: 34, icon: "tag").id(item.id)
            if let progress = item.checklistText {
                Text(progress).font(.system(size: 14)).monospacedDigit().foregroundStyle(Theme.ink3)
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("detail.progress")
            } else {
                Button(action: addCheck) { quiet("Checklist", "checklist") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("detail.checklist")
            }
        }
        .sheet(isPresented: $picking) { picker }
        // The row menu's "Pick date & time…" lands here.
        .onAppear { if router.pickDate == item.id { router.pickDate = nil; picking = true } }
        .sensoryFeedback(.selection, trigger: item.quadrant)
    }

    func quiet(_ title: String, _ icon: String) -> some View {
        HStack(spacing: 6) { Image(systemName: icon).font(.system(size: 13, weight: .medium)); Text(title) }
            .font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.ink2)
            .padding(.horizontal, 8).frame(height: 34)
            .contentShape(Rectangle())
    }

    var quadrant: some View {
        let q = item.quadrant ?? .drop
        return Menu {
            Picker("Quadrant", selection: Binding(get: { q }, set: { new in withAnimation(Motion.land) { model.setQuadrant(item.id, new) } })) {
                ForEach(Quadrant.allCases, id: \.self) { Text($0.name).tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                QuadrantGlyph(quadrant: q, size: 15)
                Text(q.name)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
            }
            .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.q(q))
            .padding(.horizontal, 11).frame(height: 34)
            .background(Theme.qTint(q), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .accessibilityLabel(q.name)
        .accessibilityHint("Moves the task to another quadrant")
        .accessibilityIdentifier("detail.quadrant")
    }

    @ViewBuilder var schedule: some View {
        if let block = model.snapshot.scheduled[item.id] {
            HStack(spacing: 2) {
                Button { picking = true } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "calendar").font(.system(size: 13, weight: .medium))
                        Text(dayName(block))
                        Text("\(hourText(block.startMin))–\(hourText(block.endMin))").font(.mono(13, .medium))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("detail.schedule.set")
                Button { model.schedule(item.id, at: nil) } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.ink2)
                        .frame(width: 32, height: 34).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear schedule")
                .accessibilityIdentifier("detail.schedule.clear")
            }
            .font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.ink)
            .padding(.leading, 11).frame(height: 34)
            .background(Theme.chip, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            Menu {
                ForEach(slots, id: \.0) { title, at in
                    Button("\(title), \(at.formatted(date: .omitted, time: .shortened))") { model.schedule(item.id, at: at) }
                }
                Divider()
                Button("Pick a date and time", systemImage: "calendar.badge.clock") { picking = true }
            } label: { quiet("Schedule", "calendar") }
                .accessibilityIdentifier("detail.schedule")
        }
    }

    var slots: [(String, Date)] {
        let cal = model.calendar, now = Clock.now
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now
        let monday = cal.nextDate(after: now, matching: DateComponents(weekday: 2), matchingPolicy: .nextTime) ?? now
        var days = [("Today", now), ("Tomorrow", tomorrow)]
        if !cal.isDate(monday, inSameDayAs: tomorrow) { days.append(("Monday", monday)) }
        return days.compactMap { title, day in model.freeSlot(on: day, now: now, for: item.id).map { (title, $0) } }
    }

    func dayName(_ block: Block) -> String {
        let date = blockStart(block, calendar: model.calendar)
        if model.calendar.isDate(date, inSameDayAs: Clock.now) { return "Today" }
        if model.calendar.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    var picker: some View {
        let block = model.snapshot.scheduled[item.id]
        let minutes = block.map { $0.endMin - $0.startMin } ?? 30
        let start = block.map { blockStart($0, calendar: model.calendar) } ?? model.freeSlot(on: Clock.now, now: Clock.now, for: item.id) ?? Clock.now
        return NavigationStack {
            VStack(spacing: 8) {
                DatePicker("Date and time", selection: Binding(get: { start }, set: { model.schedule(item.id, at: $0, minutes: minutes) }),
                           displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical).labelsHidden()
                    .accessibilityIdentifier("detail.schedule.date")
                HStack {
                    Text("Length").font(.system(size: 16))
                    Spacer()
                    DurationPicker(minutes: minutes) { model.schedule(item.id, at: start, minutes: $0) }
                }
                .padding(.horizontal, 8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .navigationTitle("Schedule").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if block == nil { model.schedule(item.id, at: start, minutes: minutes) }
                        picking = false
                    }
                    .accessibilityIdentifier("detail.schedule.done")
                }
            }
        }
        .presentationDetents([.height(560), .large])
        .tint(Theme.cobalt)
    }
}

/// A block's start as a date.
func blockStart(_ block: Block, calendar: Calendar = .current) -> Date {
    let p = block.date.split(separator: "-").compactMap { Int($0) }
    let day = p.count == 3 ? calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) : nil
    return (day ?? Date()).addingTimeInterval(TimeInterval(block.startMin * 60))
}
