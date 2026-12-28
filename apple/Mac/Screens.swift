import NookKit
import SwiftUI

// MARK: Today

struct TodayScreen: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Namespace var ns

    var body: some View {
        let s = model.snapshot
        let busy = s.busyDates
        let planned = s.blocks.reduce(0) { $0 + $1.endMin - $1.startMin }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    ForEach(model.weekDates, id: \.self) { date in
                        let on = Calendar.current.isDate(date, inSameDayAs: model.selectedDate)
                        Button { withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { model.selectedDate = date } } label: {
                            HStack(spacing: 7) {
                                Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(on ? .white.opacity(0.85) : Theme.ink3)
                                Text(date.formatted(.dateTime.day())).font(.mono(14, .semibold)).foregroundStyle(on ? .white : Theme.ink)
                                if busy.contains(dayString(date)) { Circle().fill(on ? Color.white : Theme.cobalt).frame(width: 4.5, height: 4.5) }
                            }
                            .fixedSize()
                            .padding(.horizontal, 12).frame(height: 36)
                            .background {
                                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.subtle)
                                if on { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.cobalt).matchedGeometryEffect(id: "day", in: ns) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                    Spacer(minLength: 12)
                    if planned > 0 {
                        Text("\(planned / 60)h \(planned % 60)m planned").font(.mono(12)).foregroundStyle(Theme.ink3).lineLimit(1)
                            .layoutPriority(-1)
                    }
                }
                .padding(.bottom, 22)

                HStack(alignment: .top, spacing: 32) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label3("Time blocks")
                        if !past {
                            AddField(prompt: isToday ? "Add a task to today" : "Add a task to \(model.selectedDate.formatted(.dateTime.weekday(.wide)))",
                                     id: "today.add") { t in
                                withAnimation(Motion.snappy) { model.addTaskToSelectedDay(t) }
                                ui.toast(isToday ? "Added to Do and today's plan" : "Added to Plan")
                            }
                            .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .padding(.bottom, 8)
                        }
                        Timeline(hourHeight: 54, compact: false) { open($0) }
                    }
                    .frame(maxWidth: .infinity)
                    Rectangle().fill(Theme.line).frame(width: 1)
                    VStack(alignment: .leading, spacing: 0) {
                        Label3("Day note").padding(.bottom, 14)
                        DayNoteBody(size: 14).padding(.bottom, 28)
                        let linked = s.dayNote.map { model.mentions(in: $0.body) } ?? []
                        if !linked.isEmpty {
                            Rectangle().fill(Theme.line).frame(height: 1).padding(.bottom, 16)
                            Label3("Linked in today").padding(.bottom, 10)
                            VStack(spacing: 8) {
                                ForEach(linked) { item in
                                    Button { open(item) } label: { linkedCard(item) }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .frame(minWidth: 260, idealWidth: 370, maxWidth: 370)
                }
            }
            .padding(.horizontal, 28).padding(.top, 20).padding(.bottom, 40)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today")
    }

    var isToday: Bool { Calendar.current.isDateInToday(model.selectedDate) }
    var past: Bool { !isToday && model.selectedDate < Clock.now }

    func linkedCard(_ item: Item) -> some View {
        let q = item.quadrant
        let color = q.map(Theme.q) ?? (item.kind == .link ? Theme.cobalt : Theme.ink2)
        var sub: String
        if item.kind == .task {
            sub = "Task · \(q?.name ?? "")"
            if let b = model.block(for: item) { sub += " · \(hourText(b.startMin))–\(hourText(b.endMin))" }
        } else {
            sub = libraryMeta(item)
        }
        return LinkedCard(title: item.title, sub: sub, icon: item.kind == .task ? "checkmark.circle" : Theme.symbol(item.kind), color: color)
    }

    func open(_ item: Item) {
        withAnimation(Motion.snappy) {
            ui.screen = .inbox
            ui.selection = item.id
            ui.inspectorShown = true
        }
    }
}

/// `TIME BLOCKS`: an uppercase tracked label.
struct Label3: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.ink3)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: Matrix

/// A continuous 2×2 plane: urgent on the left, important on top. Tasks drag 1:1 across the axes.
struct MatrixView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    /// Quadrant frames in the "matrix" space, for hit-testing a dragged task.
    @State var frames: [Quadrant: CGRect] = [:]
    @State var hovered: Quadrant?
    @State var lifted: Quadrant?

    var body: some View {
        let s = model.snapshot
        VStack(spacing: 0) {
            HStack {
                Text("URGENT").font(.mono(10.5, .semibold)).tracking(1.1).foregroundStyle(Theme.q(.do)).frame(maxWidth: .infinity)
                Text("NOT URGENT").font(.mono(10.5, .semibold)).tracking(1.1).foregroundStyle(Theme.ink3).frame(maxWidth: .infinity)
            }
            .padding(.bottom, 10)
            .accessibilityHidden(true)

            VStack(spacing: 0) {
                row(.do, .plan, s)
                Rectangle().fill(Theme.strongLine).frame(height: 1)
                row(.delegate, .drop, s)
            }
            .coordinateSpace(.named("matrix"))
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        }
        .padding(.horizontal, 26).padding(.vertical, 18)
        .sensoryFeedback(.alignment, trigger: hovered)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("matrix")
        .sidePanel(ui.selection != nil) {
            if let id = ui.selection, let item = model.item(id), item.deletedAt == nil { DetailPanel(item: item) }
        }
    }

    func row(_ a: Quadrant, _ b: Quadrant, _ s: Snapshot) -> some View {
        HStack(spacing: 0) {
            cell(a, s)
            Rectangle().fill(Theme.strongLine).frame(width: 1)
            cell(b, s)
        }
        .zIndex(lifted == a || lifted == b ? 1 : 0)
    }

    func cell(_ q: Quadrant, _ s: Snapshot) -> some View {
        QuadrantCell(quadrant: q, tasks: s.matrix[q] ?? [], open: s.openCount(q),
                     targeted: hovered == q && lifted != nil && lifted != q, target: hovered, drag: drag)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("matrix")) } action: { frames[q] = $0 }
            .zIndex(lifted == q ? 1 : 0)
    }

    var drag: MatrixDrag {
        MatrixDrag(
            began: { lifted = $0 },
            moved: { point in
                let q = quadrant(at: point)
                if q != hovered { withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { hovered = q } }
            },
            ended: { task, point in
                defer { withAnimation(Motion.snappy) { hovered = nil; lifted = nil } }
                guard let q = quadrant(at: point) ?? nearest(point), q != task.quadrant else { return false }
                withAnimation(Motion.pick(Motion.land, reduce: reduceMotion)) { model.setQuadrant(task.id, q) }
                return true
            })
    }

    func quadrant(at p: CGPoint) -> Quadrant? { frames.first { $0.value.contains(p) }?.key }

    /// A flick can project past the plane; land in the quadrant closest to where it was going.
    func nearest(_ p: CGPoint) -> Quadrant? {
        frames.min { a, b in hypot(a.value.midX - p.x, a.value.midY - p.y) < hypot(b.value.midX - p.x, b.value.midY - p.y) }?.key
    }
}

/// Callbacks a task row reports its drag through, in the "matrix" space.
struct MatrixDrag {
    let began: (Quadrant) -> Void
    let moved: (CGPoint) -> Void
    /// Returns whether the task moved to another quadrant.
    let ended: (Item, CGPoint) -> Bool
}

struct QuadrantCell: View {
    @Environment(NookModel.self) var model
    let quadrant: Quadrant
    let tasks: [Item]
    let open: Int
    let targeted: Bool
    let target: Quadrant?
    let drag: MatrixDrag

    var body: some View {
        let c = Theme.q(quadrant)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                QuadrantGlyph(quadrant: quadrant, size: 15)
                Text(quadrant.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                Text("\(open)").font(.mono(12, .medium)).foregroundStyle(c)
                    .padding(.horizontal, 6).padding(.vertical, 1.5)
                    .background(Theme.qTint(quadrant), in: Capsule())
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("matrix.count.\(quadrant.rawValue)")
                Spacer()
                Text(Theme.job(quadrant)).font(.system(size: 11.5)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
            .padding(.bottom, 12)

            VStack(spacing: 6) {
                ForEach(tasks) { task in
                    MatrixTaskRow(task: task, quadrant: quadrant, target: target, drag: drag)
                }
                if !targeted {
                    AddField(prompt: "Add a task", id: "matrix.add.\(quadrant.rawValue)") { t in
                        withAnimation(Motion.snappy) { model.captureTask(t, quadrant: quadrant) }
                    }
                    .padding(.horizontal, -10)
                }
                if targeted {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.to.line.compact").font(.system(size: 11, weight: .semibold))
                        Text("Drop to \(dropPhrase)").font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(c)
                    .frame(maxWidth: .infinity).frame(height: 32)
                    .background(Theme.qTint(quadrant), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(c.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(targeted ? Theme.qTint(quadrant).opacity(0.6) : Theme.surface)
        .overlay(Rectangle().strokeBorder(targeted ? c.opacity(0.45) : .clear, lineWidth: 2))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quadrant.\(quadrant.rawValue)")
    }

    var dropPhrase: String {
        switch quadrant {
        case .do: "mark urgent & important"
        case .plan: "schedule it"
        case .delegate: "hand it off"
        case .drop: "let it go"
        }
    }
}

/// A task that follows the pointer 1:1 from where it was grabbed, with a slight tilt. On release its
/// velocity is projected forward to pick the quadrant; otherwise it springs home carrying that velocity.
struct MatrixTaskRow: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    let task: Item
    let quadrant: Quadrant
    let target: Quadrant?
    let drag: MatrixDrag
    @State var offset: CGSize = .zero
    @State var dragging = false

    var body: some View {
        let moving = dragging ? (target ?? quadrant) : quadrant
        let crossing = dragging && moving != quadrant
        HStack(spacing: 10) {
            if dragging {
                QuadrantGlyph(quadrant: moving, size: 15)
                    .id(moving)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            } else {
                TaskCheck(item: task, size: 15) { model.toggleDone(task) }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(task.title).font(.system(size: 13, weight: dragging ? .semibold : .medium))
                    .foregroundStyle(task.isDone ? Theme.ink3 : Theme.ink)
                    .strikethrough(task.isDone, color: Theme.ink3)
                    .lineLimit(1)
                if crossing {
                    Text("Moving \(quadrant.name) → \(moving.name)").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.q(moving))
                }
            }
            Spacer(minLength: 8)
            if dragging {
                ForEach(task.tags.prefix(1), id: \.self) { TagChip(text: "#\($0)") }
            } else {
                Text(meta).font(.mono(11)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
        }
        .padding(.horizontal, dragging ? 12 : 10)
        .frame(minHeight: dragging ? 48 : 36)
        .background(dragging ? Theme.surface : (selected ? Theme.cobaltTint : Theme.canvas), in: RoundedRectangle(cornerRadius: dragging ? 10 : 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: dragging ? 10 : 8, style: .continuous)
            .strokeBorder(dragging ? Theme.q(moving).opacity(0.6) : (selected ? Theme.cobalt.opacity(0.28) : .clear), lineWidth: dragging ? 1.5 : 1))
        .shadow(color: .black.opacity(dragging ? 0.18 : 0), radius: 18, y: 12)
        .rotationEffect(.degrees(dragging && !reduceMotion ? -1.8 : 0))
        .scaleEffect(dragging && !reduceMotion ? 1.02 : 1)
        .offset(offset)
        .zIndex(dragging ? 1 : 0)
        .animation(Motion.pick(Motion.snappy, reduce: reduceMotion), value: moving)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(Motion.snappy) { ui.selection = selected ? nil : task.id } }
        .contextMenu { ItemMenu(item: task) }
        .gesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named("matrix"))
                .onChanged { v in
                    if !dragging {
                        withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { dragging = true }
                        drag.began(quadrant)
                    }
                    offset = v.translation
                    drag.moved(v.location)
                }
                .onEnded { v in
                    let rest = CGPoint(x: v.location.x + Motion.project(v.velocity.width),
                                       y: v.location.y + Motion.project(v.velocity.height))
                    let moved = drag.ended(task, rest)
                    let back: Animation = reduceMotion ? Motion.fade
                        : (moved ? Motion.land : .interpolatingSpring(mass: 1, stiffness: 250, damping: 32, initialVelocity: 0))
                    withAnimation(back) {
                        offset = .zero
                        dragging = false
                    }
                })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("matrix.task.\(task.title)")
        .accessibilityActions {
            ForEach(Quadrant.allCases.filter { $0 != quadrant }, id: \.self) { q in
                Button("Move to \(q.name)") { withAnimation(Motion.land) { model.setQuadrant(task.id, q) } }
            }
        }
    }

    var selected: Bool { ui.selection == task.id }

    var meta: String {
        if let b = model.block(for: task) { return "\(hourText(b.startMin))–\(hourText(b.endMin))" }
        let sub = plainText(task.subtitle)
        return sub == task.title ? "" : sub
    }
}

// MARK: Notes

/// A flat note list beside a calm writing view. No folders: notes connect through @mentions.
struct NotesView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @State var selected: String?

    var body: some View {
        let notes = model.snapshot.notes
        let current = notes.first { $0.id == selected } ?? notes.first
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text("ALL NOTES").font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.ink3)
                    Text("\(notes.count)").font(.mono(11, .medium)).foregroundStyle(Theme.ink3).accessibilityIdentifier("count.notes")
                    Spacer()
                    if !notes.isEmpty { Text("Edited").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.ink3) }
                    Button { newNote() } label: {
                        Image(systemName: "square.and.pencil").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.cobalt)
                            .frame(width: 24, height: 24).background(Theme.cobaltTint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("New note")
                    .accessibilityLabel("New note")
                }
                .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(Array(notes.enumerated()), id: \.element.id) { i, note in
                            noteRow(note, on: note.id == current?.id, last: i == notes.count - 1)
                        }
                        if notes.isEmpty { EmptyRow("No notes yet") }
                    }
                    .padding(.horizontal, 10)
                }
                HStack(spacing: 6) {
                    Image(systemName: "at").font(.system(size: 11, weight: .semibold))
                    Text("Flat list · connect notes with @mentions").font(.system(size: 11))
                }
                .foregroundStyle(Theme.ink3)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
            }
            .frame(width: 284)
            // Stops at the toolbar, as every screen's content does.
            .background(Theme.inspector, ignoresSafeAreaEdges: [])
            Rectangle().fill(Theme.line).frame(width: 1)
            ScrollView {
                if let current {
                    NoteDetail(note: current)
                        .frame(maxWidth: 600, alignment: .leading)
                        .padding(.horizontal, 44).padding(.top, 26).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id(current.id)
                        .transition(.opacity)
                } else {
                    VStack(spacing: 14) {
                        EmptyState(icon: "doc.text", title: "No notes yet",
                                   message: "Capture a note with ⌘K, or share one in. Link notes to anything with @mentions.")
                        Button("New Note") { newNote() }.controlSize(.large)
                    }
                    .padding(.top, 120)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notes")
    }

    func newNote() {
        guard let id = model.newNote() else { return }
        withAnimation(Motion.snappy) { selected = id }
    }

    func noteRow(_ note: Item, on: Bool, last: Bool) -> some View {
        let backlinks = model.backlinks(note.id).count
        return VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(Motion.snappy) { selected = note.id } } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(note.title).font(.system(size: 13.5, weight: on ? .semibold : .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(listDate(note)).font(.mono(11, on ? .medium : .regular)).foregroundStyle(on ? Theme.cobalt : Theme.ink3)
                    }
                    Text(model.snippet(note)).font(.system(size: 12)).foregroundStyle(on ? Theme.ink2 : Theme.ink3).lineSpacing(2).lineLimit(2)
                    if backlinks > 0 {
                        HStack(spacing: 4) {
                            Image(systemName: "link").font(.system(size: 9.5, weight: .semibold))
                            Text(backlinks == 1 ? "1 backlink" : "\(backlinks) backlinks").font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(on ? Theme.cobalt : Theme.ink3)
                        .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(on ? Theme.cobaltTint : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? Theme.cobalt.opacity(0.28) : .clear, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu { ItemMenu(item: note, showOpen: false) }
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("note.\(note.title)")
            if !on && !last {
                Rectangle().fill(Theme.line).frame(height: 0.75).padding(.horizontal, 12).padding(.top, 3)
            }
        }
    }

    func listDate(_ note: Item) -> String {
        let date = Date(timeIntervalSince1970: Double(note.updatedAt) / 1000)
        if Calendar.current.isDateInToday(date) { return hourText(Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)) }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}

struct NoteDetail: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let note: Item

    var body: some View {
        let mentions = model.mentions(in: note.body)
        let backlinks = model.backlinks(note.id)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("EDITED \(model.editedText(note).uppercased()) · \(counted(mentions.count, "MENTION", "MENTIONS")) · \(counted(backlinks.count, "BACKLINK", "BACKLINKS"))")
                    .font(.mono(11, .medium)).foregroundStyle(Theme.ink3).lineLimit(1)
                Spacer()
            }
            .padding(.bottom, 10)
            EditableTitle(item: note, size: 26).padding(.bottom, 14)
                .accessibilityIdentifier("note.title")
            ClickToEdit(text: note.body, placeholder: "Start writing. Type @ to mention an item.", size: 14.5, minHeight: 320,
                        save: { model.edit(note.id, title: note.title, body: $0) }) {
                NoteBody(note: note)
            }
            .accessibilityIdentifier("note.body")
            if !backlinks.isEmpty {
                Rectangle().fill(Theme.line).frame(height: 1).padding(.top, 14).padding(.bottom, 14)
                HStack(spacing: 7) {
                    Text("MENTIONED IN").font(.system(size: 11, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.ink3)
                    Text("\(backlinks.count)").font(.mono(11, .medium)).foregroundStyle(Theme.ink3)
                    Spacer()
                    Text("Automatic backlinks").font(.system(size: 11.5)).foregroundStyle(Theme.ink3)
                }
                .padding(.bottom, 10)
                VStack(spacing: 8) {
                    ForEach(backlinks) { from in
                        BacklinkCard(title: from.mentionTitle, subtitle: model.backlinkSubtitle(from), kind: MentionKind(from))
                    }
                }
            }
        }
    }
}

// MARK: Library

struct LibraryView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        let items = model.snapshot.library.filter { ui.libraryKind == nil || $0.kind == ui.libraryKind }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if items.isEmpty {
                    EmptyState(icon: ui.libraryKind.map(Theme.symbol) ?? "books.vertical",
                               title: ui.libraryKind == nil ? "Library is empty" : "No \(kindName.lowercased()) yet",
                               message: "Share links, images, videos and text in from the share menu, or capture with ⌘K. Nook keeps a full copy.")
                        .padding(.top, 80)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 14)], spacing: 14) {
                    ForEach(items) { LibraryCard(item: $0) }
                }
                .animation(Motion.pick(Motion.move, reduce: reduceMotion), value: items)
            }
            .padding(.horizontal, 26).padding(.top, 14).padding(.bottom, 40)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library")
        .sidePanel(ui.selection != nil) {
            if let id = ui.selection, let item = model.item(id), item.deletedAt == nil { DetailPanel(item: item) }
        }
    }

    var kindName: String {
        switch ui.libraryKind {
        case .link: "Links"
        case .image: "Images"
        case .video: "Videos"
        default: "Text"
        }
    }
}

/// All / Links / Images / Videos / Text with counts, in the top bar on the Library.
struct LibraryKindBar: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        HStack(spacing: 2) {
            kindSegment(nil, "All")
            kindSegment(.link, "Links")
            kindSegment(.image, "Images")
            kindSegment(.video, "Videos")
            kindSegment(.text, "Text")
        }
        .padding(3)
        .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .fixedSize()
    }

    func kindSegment(_ kind: Kind?, _ label: String) -> some View {
        let on = ui.libraryKind == kind
        let n = kind.map(model.snapshot.libraryCount) ?? model.snapshot.library.count
        return Button { withAnimation(Motion.snappy) { ui.libraryKind = kind } } label: {
            HStack(spacing: 5) {
                Text(label).font(.system(size: 12.5, weight: on ? .semibold : .medium)).foregroundStyle(on ? Theme.ink : Theme.ink2)
                Text("\(n)").font(.mono(11)).foregroundStyle(on ? Theme.cobalt : Theme.ink3)
            }
            .padding(.horizontal, 10).frame(height: 24)
            .background(on ? Theme.surface : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .shadow(color: .black.opacity(on ? 0.06 : 0), radius: 1.5, y: 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("library.kind.\(kind?.rawValue ?? "all")")
    }
}

struct LibraryCard: View {
    @Environment(UIState.self) var ui
    let item: Item
    @State var hover = false

    var body: some View {
        Button {
            // Only the detail panel, as on iPhone: its Open in Browser button opens a link.
            withAnimation(Motion.snappy) { ui.selection = item.id }
        } label: { card }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.snappy) { hover = h } }
        .contextMenu { ItemMenu(item: item) }
        .accessibilityLabel(item.title)
        .accessibilityValue(libraryMeta(item))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("library.card.\(item.title)")
    }

    var selected: Bool { ui.selection == item.id }

    var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Theme.subtle
                switch item.kind {
                case .image: WhiteboardThumb().padding(18)
                case .video: VideoThumb()
                case .link where item.previewImage != nil:
                    AsyncImage(url: item.previewImage) { image in
                        image.resizable().scaledToFill()
                    } placeholder: { Theme.subtle }
                default:
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: Theme.symbol(item.kind)).font(.system(size: 13, weight: .medium))
                            .foregroundStyle(item.capturedByAgent ? Theme.live : Theme.cobalt)
                        Text(item.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.ink).lineLimit(3)
                    }
                    .padding(12)
                }
            }
            .frame(height: 120)
            .clipped()
            VStack(alignment: .leading, spacing: 2) {
                if item.kind == .image || item.kind == .video || (item.kind == .link && item.previewImage != nil) {
                    Text(item.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                }
                Text(libraryMeta(item)).font(.system(size: 12)).foregroundStyle(Theme.ink3).lineLimit(1)
                    .accessibilityIdentifier("library.meta")
            }
            // Two lines' height for every kind, so a grid row's cards line up.
            .frame(maxWidth: .infinity, minHeight: 33, alignment: .topLeading)
            .padding(10)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(selected ? Theme.cobalt.opacity(0.6) : Theme.line, lineWidth: selected ? 1.5 : 1))
        .shadow(color: .black.opacity(hover ? 0.12 : 0.03), radius: hover ? 12 : 3, y: hover ? 6 : 1)
        .offset(y: hover ? -1 : 0)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
