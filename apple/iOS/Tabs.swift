import NookKit
import SwiftUI

// MARK: Today

/// The day plan at the top of the Inbox, as the Mac's side panel holds it, sized for a phone. Closed (the default),
/// one row names the next block so To do stays on screen; open, it shows the week strip, the day's timeline trimmed
/// to the hours in use, and the day note. The choice is remembered.
struct TodaySection: View {
    @Environment(NookModel.self) var model
    @Environment(Router.self) var router
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @AppStorage("inboxTodayOpen") var open = false
    @State var editingNote = false
    @State var noteText = ""
    @State var notePicker = MentionPicker()
    @State var noteSelection: TextSelection?
    @FocusState var noteFocused: Bool

    var body: some View {
        let s = model.snapshot
        let isToday = Calendar.current.isDate(model.selectedDate, inSameDayAs: Clock.now)
        Section {
            Button { withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { open.toggle() } } label: {
                HStack(spacing: 10) {
                    // Today, the first block that hasn't ended; another day, its first block.
                    if let next = s.blocks.first(where: { !isToday || $0.endMin > Clock.minutes }) {
                        let q = next.itemId.flatMap { s.blockItems[$0] }?.quadrant
                        Text(hourText(next.startMin)).font(.mono(12, .semibold)).foregroundStyle(q.map(Theme.q) ?? Theme.ink2)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(q.map(Theme.qTint) ?? Theme.subtle, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        Text(next.title).font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                    } else {
                        Text(s.blocks.isEmpty ? "Nothing planned" : "Nothing left on the plan")
                            .font(.system(size: 15)).foregroundStyle(Theme.ink3)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink3)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .listRowBackground(Theme.surface)
            .accessibilityLabel(open ? "Hide the day plan" : "Show the day plan")
            .accessibilityIdentifier("today.toggle")
            if open {
                VStack(alignment: .leading, spacing: 12) {
                    WeekNav(size: 14)
                    HStack(spacing: 2) {
                        ForEach(model.weekDates, id: \.self) { date in
                            let on = Calendar.current.isDate(date, inSameDayAs: model.selectedDate)
                            Button { withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { model.selectedDate = date } } label: {
                                DayCell(date: date, selected: on, busy: s.busyDates.contains(dayString(date)))
                                    .background(on ? Theme.cobalt : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month()))
                            .accessibilityAddTraits(on ? .isSelected : [])
                            .accessibilityIdentifier("day.\(dayString(date))")
                        }
                    }
                    if s.blocks.isEmpty {
                        Text(isToday ? "Pick Today in the capture bar to block the next half hour." : "Nothing on the plan for this day.")
                            .font(.system(size: 13.5)).foregroundStyle(Theme.ink3)
                    } else {
                        let (from, to) = hours(s.blocks, isToday: isToday)
                        // A block's task pushes its detail.
                        Timeline(from: from, to: to, hourHeight: 34, compact: true) { router.open($0.id) }.padding(.top, 6)
                    }
                    Rectangle().fill(Theme.line).frame(height: 1)
                    dayNote(s)
                }
                .padding(.vertical, 6)
                .listRowBackground(Theme.surface)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("today")
                PhoneAddRow(prompt: "Add a task", id: "today.add") { model.addTaskToSelectedDay($0) }
            }
        } header: {
            HStack {
                GroupLabel(title: isToday ? "Today" : model.selectedDate.formatted(.dateTime.weekday(.wide)), count: nil, id: "today")
                Spacer()
                Text("\(counted(model.blocksLeft, "block")) left").font(.mono(11.5, .medium)).foregroundStyle(Theme.ink3).textCase(nil)
                    .accessibilityIdentifier("today.left")
            }
        }
    }

    /// The day note: mentions and words; tap (or Edit) to write it, Done saves.
    @ViewBuilder func dayNote(_ s: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("DAY NOTE").font(.mono(10.5, .semibold)).foregroundStyle(Theme.ink3)
                Spacer()
                Button(editingNote ? "Done" : "Edit") { editingNote ? saveNote() : editNote(s) }
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.cobalt)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(editingNote ? "today.note.save" : "today.note.edit")
            }
            if editingNote {
                TextField("Write about this day, @mention anything", text: $noteText, selection: $noteSelection, axis: .vertical)
                    .font(.system(size: 14)).foregroundStyle(Theme.ink)
                    .lineLimit(3...6)
                    .focused($noteFocused)
                    .accessibilityIdentifier("today.note.field")
                    .mentionPicker(notePicker, text: $noteText, selection: $noteSelection, excluding: s.dayNote?.id)
            } else if let note = s.dayNote, !note.body.isEmpty {
                MentionFlow(note.body, size: 14)
            } else {
                Button { editNote(s) } label: {
                    Text("Nothing written for this day. Tap to write.").font(.system(size: 14)).foregroundStyle(Theme.ink3)
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.note")
        .onChange(of: model.selectedDate) { if editingNote { saveNote() } }
    }

    func editNote(_ s: Snapshot) {
        noteText = s.dayNote?.body ?? ""
        editingNote = true
        // Focus once the field exists, so the keyboard comes up and the list scrolls it into view.
        Task { @MainActor in noteFocused = true }
    }

    func saveNote() {
        let t = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        if t != (model.snapshot.dayNote?.body ?? "") { model.setDayNote(t) }
        noteFocused = false
        editingNote = false
    }

    /// The hours the blocks cover (and now, today), at least two, so the timeline stays short.
    func hours(_ blocks: [Block], isToday: Bool) -> (Int, Int) {
        var from = blocks.map { $0.startMin / 60 }.min() ?? 9
        var to = blocks.map { ($0.endMin + 59) / 60 }.max() ?? 10
        if isToday {
            from = min(from, Clock.minutes / 60)
            to = max(to, Clock.minutes / 60 + 1)
        }
        return (max(0, from), min(24, max(to, from + 2)))
    }
}

// MARK: Matrix

/// A 2×2 switcher of quadrant cards over the chosen quadrant's full-width list. Swipe a row, or long-press it
/// for the row menu, to move it.
struct MatrixTab: View {
    @Environment(NookModel.self) var model
    @Environment(Router.self) var router
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var selected: Quadrant = .do
    @State var moves = 0

    var body: some View {
        let s = model.snapshot
        let tasks = s.matrix[selected] ?? []
        NavigationStack(path: router.path(.matrix)) {
            List {
                Section {
                    PhoneHeader(eyebrow: counted(model.openTasks, "open task"), title: "Matrix").bareRow(top: 4)
                    Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                        GridRow { card(.do, s); card(.plan, s) }
                        GridRow { card(.delegate, s); card(.drop, s) }
                    }
                    .bareRow(top: 6, bottom: 4)
                }
                Section {
                    if tasks.isEmpty {
                        Text("Nothing here. Swipe a task in another quadrant to move it.").font(.subheadline).foregroundStyle(Theme.ink3)
                            .listRowBackground(Theme.surface)
                    }
                    ForEach(tasks) { task in
                        HStack(spacing: 12) {
                            TaskCheck(item: task, size: 20) { model.toggleDone(task) }
                            OpenTask(item: task) { PhoneRowText(title: task.title, sub: meta(task), done: task.isDone) }
                        }
                        .listRowBackground(Theme.surface)
                        .contentShape(Rectangle())
                        .rowMenu(task)
                        .swipeActions(edge: .trailing) {
                            ForEach(Quadrant.allCases.filter { $0 != selected }.reversed(), id: \.self) { other in
                                Button(other.name) { move([task.id], to: other) }.tint(Theme.q(other))
                                    .accessibilityIdentifier("matrix.swipe.\(other.rawValue)")
                            }
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("matrix.task.\(task.title)")
                        .accessibilityActions {
                            ForEach(Quadrant.allCases.filter { $0 != selected }, id: \.self) { q in
                                Button("Move to \(q.name)") { move([task.id], to: q) }
                            }
                        }
                    }
                    PhoneAddRow(prompt: "Add a task", id: "matrix.add") { model.captureTask($0, quadrant: selected) }
                } header: {
                    HStack {
                        GroupLabel(title: "\(selected.name) · \(Theme.job(selected))", count: nil, id: "matrix.list", color: Theme.q(selected))
                        Spacer()
                        Text("Swipe to move").font(.system(size: 11)).foregroundStyle(Theme.ink3).textCase(nil)
                    }
                }
                CompletedSection(tasks: s.completed)
            }
            .alcoveList()
            .animation(Motion.pick(Motion.move, reduce: reduceMotion), value: tasks)
            .toolbar(.hidden, for: .navigationBar)
            .sensoryFeedback(.impact(weight: .medium), trigger: moves)
            .sensoryFeedback(.selection, trigger: selected)
            .itemDetailDestination()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("matrix")
    }

    func card(_ q: Quadrant, _ s: Snapshot) -> some View {
        let on = selected == q
        let c = Theme.q(q)
        return Button { withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { selected = q } } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    QuadrantGlyph(quadrant: q, size: 15)
                    Spacer()
                    Text("\(s.openCount(q))").font(.mono(19, .bold)).foregroundStyle(on ? c : Theme.ink)
                        .contentTransition(.numericText())
                        .accessibilityIdentifier("matrix.count.\(q.rawValue)")
                }
                Text(q.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                Text(Theme.job(q)).font(.system(size: 11.5)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(on ? Theme.qTint(q) : Theme.surface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(on ? c.opacity(0.55) : Theme.line, lineWidth: on ? 1.5 : 0.75))
                        .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("matrix.card.\(q.rawValue)")
    }

    func meta(_ task: Item) -> String {
        if let b = model.block(for: task) { return "\(hourText(b.startMin))–\(hourText(b.endMin))" }
        return plainText(task.subtitle)
    }

    @discardableResult
    func move(_ ids: [String], to q: Quadrant) -> Bool {
        withAnimation(Motion.pick(Motion.land, reduce: reduceMotion)) { for id in ids { model.setQuadrant(id, q) } }
        moves += 1
        return !ids.isEmpty
    }
}

// MARK: Library

struct LibraryTab: View {
    @Environment(NookModel.self) var model
    @Environment(Router.self) var router
    @State var kind: Kind?

    var body: some View {
        let items = model.snapshot.library.filter { kind == nil || $0.kind == kind }
        NavigationStack(path: router.path(.library)) {
            List {
                Section {
                    PhoneHeader(eyebrow: counted(model.snapshot.library.count, "full copy", "full copies"), title: "Library") {
                        TagsButton(id: "library.tags")
                    }
                    .bareRow(top: 4)
                    Segmented(options: [(nil, "All"), (.link, "Links"), (.image, "Images"), (.video, "Videos"), (.text, "Text")],
                              selection: $kind) { "library.kind.\($0?.rawValue ?? "all")" }
                        .bareRow(top: 6, bottom: 2)
                }
                Section {
                    ForEach(items) { item in
                        NavigationLink(value: ItemRoute(id: item.id)) {
                            HStack(spacing: 12) {
                                KindThumb(item: item, width: 44, height: 42)
                                PhoneRowText(title: item.title, sub: libraryMeta(item), agent: item.capturedByAgent)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        .listRowBackground(Theme.surface)
                        .rowMenu(item)
                        .accessibilityIdentifier("library.\(item.title)")
                    }
                    if items.isEmpty {
                        Text("Nothing here yet. Share links, images, videos or text into Nook to keep a full copy.")
                            .font(.subheadline).foregroundStyle(Theme.ink3).listRowBackground(Theme.surface)
                    }
                } header: {
                    GroupLabel(title: kind.map { "\($0.rawValue)s" } ?? "Everything", count: items.count, id: "library")
                }
            }
            .alcoveList()
            .animation(Motion.snappy, value: kind)
            .toolbar(.hidden, for: .navigationBar)
            .itemDetailDestination()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library")
    }
}
