import NookKit
import SwiftUI

// MARK: Tasks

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
                // Each row takes half the height whatever its tasks: a long quadrant scrolls inside.
                row(.do, .plan, s).frame(maxHeight: .infinity)
                Rectangle().fill(Theme.strongLine).frame(height: 1)
                row(.delegate, .drop, s).frame(maxHeight: .infinity)
            }
            .coordinateSpace(.named("matrix"))
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))

            CompletedSection(tasks: s.completed, maxHeight: 240).padding(.top, 14)
        }
        .padding(.horizontal, 26).padding(.top, 18).padding(.bottom, 80)
        .sensoryFeedback(.alignment, trigger: hovered)
        .rowKeys(Quadrant.allCases.flatMap { s.matrix[$0] ?? [] }.filter { !$0.isDone }.map(\.id), ui: ui)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("matrix")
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
                     targeted: hovered == q && lifted != nil && lifted != q, target: hovered, dragging: lifted != nil, drag: drag)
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
    /// A task is being dragged: the list stops clipping so the lifted row can leave its quadrant.
    let dragging: Bool
    let drag: MatrixDrag

    var body: some View {
        let c = Theme.q(quadrant)
        VStack(alignment: .leading, spacing: 0) {
            // A fixed-height heading so the four line up whatever their glyphs and counts.
            HStack(alignment: .center, spacing: 8) {
                QuadrantGlyph(quadrant: quadrant, size: 15).frame(width: 16, height: 16)
                Text(quadrant.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                Text("\(open)").font(.mono(12, .medium)).foregroundStyle(c)
                    .padding(.horizontal, 6).padding(.vertical, 1.5)
                    .background(Theme.qTint(quadrant), in: Capsule())
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("matrix.count.\(quadrant.rawValue)")
                Spacer()
                Text(Theme.job(quadrant)).font(.system(size: 11.5)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
            .frame(height: 22)
            .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(tasks) { task in
                        MatrixTaskRow(task: task, quadrant: quadrant, target: target, drag: drag)
                    }
                }
            }
            .scrollClipDisabled(dragging)
            .scrollIndicators(.automatic)
            .frame(maxHeight: .infinity)

            VStack(spacing: 6) {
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
            .padding(.top, 4)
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
                ForEach(task.tags.prefix(1), id: \.self) { TagChip(tag: $0) }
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
        .clickable()
        .onTapGesture { withAnimation(Motion.snappy) { ui.highlight = task.id; ui.selection = ui.selection == task.id ? nil : task.id } }
        .itemMenu(task)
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

    var selected: Bool { ui.selection == task.id || ui.highlight == task.id }

    var meta: String {
        if let b = model.snapshot.scheduled[task.id] { return scheduleText(b, calendar: model.calendar) }
        let sub = plainText(task.subtitle)
        return sub == task.title ? "" : sub
    }
}

// MARK: Notes

/// Notes as a grid of cards, Recent (by when they were edited) or By tag. A card opens the note as a full page.
struct NotesView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        let notes = model.snapshot.notes
        let groups = ui.notesByTag ? Self.byTag(notes) : Self.recent(notes, now: Clock.now)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if notes.isEmpty {
                    VStack(spacing: 14) {
                        EmptyState(icon: "doc.text", title: "No notes yet",
                                   message: "Start one with New note, or share one in. Link notes to anything with @mentions.")
                        Button("New Note") { NewNoteButton.create(model: model, ui: ui) }.controlSize(.large)
                    }
                    .padding(.top, 100)
                }
                ForEach(groups, id: \.title) { group in
                    SectionRule(title: group.title, count: group.notes.count, id: "notes.\(group.title)")
                        .padding(.top, group.title == groups.first?.title ? 0 : 28).padding(.bottom, 12)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 340), spacing: 14, alignment: .top)], alignment: .leading, spacing: 14) {
                        ForEach(group.notes) { NoteCard(note: $0) }
                    }
                }
            }
            .animation(Motion.pick(Motion.move, reduce: reduceMotion), value: ui.notesByTag)
            .padding(.horizontal, 32).padding(.top, 22).padding(.bottom, 96)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(RowKeys(ids: notes.map(\.id), current: ui.highlight,
                          highlight: { ui.highlight = $0 }, open: { id in withAnimation(Motion.snappy) { ui.page = id } }))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notes")
    }

    struct Group { let title: String; let notes: [Item] }

    /// This week, then the rest of this month, then one group per earlier month.
    static func recent(_ notes: [Item], now: Date, calendar: Calendar = .current) -> [Group] {
        var out: [(String, [Item])] = []
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        for note in notes {
            let date = Date(timeIntervalSince1970: Double(note.updatedAt) / 1000)
            let title: String
            if date >= weekAgo {
                title = "This week"
            } else if calendar.isDate(date, equalTo: now, toGranularity: .month) {
                title = "Earlier in \(date.formatted(.dateTime.month(.wide)))"
            } else if calendar.isDate(date, equalTo: now, toGranularity: .year) {
                title = date.formatted(.dateTime.month(.wide))
            } else {
                title = date.formatted(.dateTime.month(.wide).year())
            }
            if let i = out.firstIndex(where: { $0.0 == title }) { out[i].1.append(note) } else { out.append((title, [note])) }
        }
        return out.map { Group(title: $0.0, notes: $0.1) }
    }

    /// One group per tag, by name, then the untagged. A note with two tags shows in both.
    static func byTag(_ notes: [Item]) -> [Group] {
        let tags = Set(notes.flatMap(\.tags)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        var out = tags.map { tag in Group(title: "#\(tag)", notes: notes.filter { $0.tags.contains(tag) }) }
        let untagged = notes.filter(\.tags.isEmpty)
        if !untagged.isEmpty { out.append(Group(title: "Untagged", notes: untagged)) }
        return out
    }
}

/// A note in the grid: title, a few lines of its text, its tags, backlinks and when it was edited.
struct NoteCard: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let note: Item
    @State var hover = false

    var body: some View {
        let backlinks = model.backlinks(note.id).count
        let snippet = model.snippet(note)
        let selected = ui.highlight == note.id
        Button { withAnimation(Motion.snappy) { ui.highlight = note.id; ui.page = note.id } } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(note.title.isEmpty ? "Untitled" : note.title).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(Theme.ink)
                    .lineLimit(2).multilineTextAlignment(.leading)
                Text(snippet.isEmpty ? "No text yet" : snippet).font(.system(size: 13)).foregroundStyle(Theme.ink2)
                    .lineSpacing(3).lineLimit(4).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    ForEach(note.tags.prefix(2), id: \.self) { TagChip(text: "#\($0)") }
                    if backlinks > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "at").font(.system(size: 10, weight: .semibold))
                            Text("\(backlinks)").font(.mono(11))
                        }
                        .foregroundStyle(Theme.ink3)
                        .help(counted(backlinks, "backlink"))
                    }
                    Spacer(minLength: 0)
                    Text(Date(timeIntervalSince1970: Double(note.updatedAt) / 1000).formatted(.dateTime.day().month(.abbreviated)))
                        .font(.mono(11)).foregroundStyle(Theme.ink3)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 168, maxHeight: 168, alignment: .topLeading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(selected ? Theme.cobalt.opacity(0.6) : (hover ? Theme.strongLine : Theme.line), lineWidth: selected ? 1.5 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain).clickable()
        .onHover { h in withAnimation(Motion.snappy) { hover = h } }
        .itemMenu(note)
        .accessibilityLabel(note.title)
        .accessibilityIdentifier("note.\(note.title)")
    }
}

/// Recent / By tag in the top bar on Notes.
struct NotesGroupBar: View {
    @Environment(UIState.self) var ui

    var body: some View {
        HStack(spacing: 2) {
            segment(false, "Recent")
            segment(true, "By tag")
        }
        .padding(3)
        .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .fixedSize()
    }

    func segment(_ byTag: Bool, _ label: String) -> some View {
        let on = ui.notesByTag == byTag
        return Button { withAnimation(Motion.snappy) { ui.notesByTag = byTag } } label: {
            Text(label).font(.system(size: 12.5, weight: on ? .semibold : .medium)).foregroundStyle(on ? Theme.ink : Theme.ink2)
                .padding(.horizontal, 10).frame(height: 24)
                .background(on ? Theme.surface : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .shadow(color: .black.opacity(on ? 0.06 : 0), radius: 1.5, y: 1)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("notes.group.\(byTag ? "tag" : "recent")")
    }
}

/// "New note" in the top bar on Notes: a blank note, open as a page.
struct NewNoteButton: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        Button { Self.create(model: model, ui: ui) } label: {
            Label("New note", systemImage: "plus").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 11).frame(height: 28)
                .background(Theme.cobaltFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .help("New note")
        .accessibilityIdentifier("notes.new")
    }

    static func create(model: NookModel, ui: UIState) {
        guard let id = model.newNote() else { return }
        withAnimation(Motion.snappy) { ui.page = id }
    }
}

struct NoteDetail: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let note: Item
    /// On a full page the title is larger and the meta line moves to the top bar.
    var page = false

    var body: some View {
        let mentions = model.mentions(in: note.body)
        let backlinks = model.backlinks(note.id)
        VStack(alignment: .leading, spacing: 0) {
            if !page {
                // Counts only when there are some: "0 mentions · 0 backlinks" is noise.
                Text((["EDITED \(model.editedText(note).uppercased())"]
                      + (mentions.isEmpty ? [] : [counted(mentions.count, "MENTION", "MENTIONS")])
                      + (backlinks.isEmpty ? [] : [counted(backlinks.count, "BACKLINK", "BACKLINKS")])).joined(separator: " · "))
                    .font(.mono(11, .medium)).foregroundStyle(Theme.ink3).lineLimit(1)
                    .padding(.bottom, 10)
            }
            EditableTitle(item: note, size: page ? 30 : 24).padding(.bottom, 10)
                .accessibilityIdentifier("note.title")
            TagEditor(item: note).id(note.id).padding(.bottom, 14)
            ClickToEdit(text: note.body, placeholder: "Start writing. Type @ to mention an item.", size: 14.5, minHeight: page ? 320 : 80, itemID: note.id,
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
                        BacklinkCard(title: from.mentionTitle, subtitle: model.backlinkSubtitle(from), kind: MentionKind(from), id: from.id)
                    }
                }
            }
        }
        // A note left with nothing in it is discarded rather than kept as "Untitled".
        .onDisappear { discardIfEmpty(note.id) }
        .onChange(of: note.id) { old, _ in discardIfEmpty(old) }
    }

    func discardIfEmpty(_ id: String) {
        // After a beat, so an edit the editor saves as it closes lands first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [model] in
            guard let n = model.item(id), n.kind == .note, n.day == nil, n.tags.isEmpty,
                  ["", "Untitled"].contains(n.title.trimmingCharacters(in: .whitespacesAndNewlines)),
                  n.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            model.delete(id)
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
                               message: "Share links, images and videos in from the share menu, or capture a link below. Nook keeps a full copy.")
                        .padding(.top, 80)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 14)], spacing: 14) {
                    ForEach(items) { LibraryCard(item: $0) }
                }
                .animation(Motion.pick(Motion.move, reduce: reduceMotion), value: items)
            }
            .padding(.horizontal, 32).padding(.top, 22).padding(.bottom, 96)
        }
        .rowKeys(items.map(\.id), ui: ui)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library")
    }

    var kindName: String {
        switch ui.libraryKind {
        case .image: "Images"
        case .video: "Videos"
        default: "Links"
        }
    }
}

/// All / Links / Images / Videos with counts, in the top bar on the Library.
struct LibraryKindBar: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        HStack(spacing: 2) {
            kindSegment(nil, "All")
            kindSegment(.link, "Links")
            kindSegment(.image, "Images")
            kindSegment(.video, "Videos")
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
        .buttonStyle(.plain).clickable()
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
            // The peek, as on iPhone the detail: its Open in Browser button opens a link.
            withAnimation(Motion.snappy) { ui.highlight = item.id; ui.selection = item.id }
        } label: { card }
        .buttonStyle(.plain).clickable()
        .onHover { h in withAnimation(Motion.snappy) { hover = h } }
        .itemMenu(item)
        .accessibilityLabel(item.title)
        .accessibilityValue(libraryMeta(item))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("library.card.\(item.title)")
    }

    var selected: Bool { ui.selection == item.id || ui.highlight == item.id }

    var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The column sets the width and the thumb is fixed height; the image fills an overlay, so a wide one
            // can't size the card.
            Theme.subtle
                .frame(maxWidth: .infinity).frame(height: 120)
                .overlay { thumb }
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

    @ViewBuilder var thumb: some View {
        switch item.kind {
        case .image: MediaThumb(item: item, maxSide: 260) { WhiteboardThumb().padding(18) }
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
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: Tags

/// Everything carrying one tag (`ui.tag`), newest edit first; a row opens in the peek.
struct TagView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        let tag = ui.tag ?? ""
        let items = model.tagged(tag)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SectionRule(title: "#\(tag)", count: items.count, id: "tag").padding(.bottom, 8)
                VStack(spacing: 2) {
                    ForEach(items) { item in
                        if item.kind == .task { TaskRow(item: item) } else { SavedRow(item: item) }
                    }
                    if items.isEmpty { EmptyRow("Nothing is tagged #\(tag) any more.") }
                }
                .animation(Motion.pick(Motion.move, reduce: reduceMotion), value: items)
            }
            .frame(maxWidth: 920, alignment: .leading)
            .padding(.horizontal, 32).padding(.top, 22).padding(.bottom, 96)
            .frame(maxWidth: .infinity)
        }
        .rowKeys(items.map(\.id), ui: ui)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tag")
    }
}
