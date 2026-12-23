import NookKit
import SwiftUI

// MARK: Today

struct TodayTab: View {
    @Environment(NookModel.self) var model
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        let busy = model.snapshot.busyDates
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhoneHeader(eyebrow: model.selectedDate.formatted(.dateTime.month(.wide).year()), title: "Today") {
                        Text("\(counted(model.blocksLeft, "block")) left").font(.mono(12, .medium)).foregroundStyle(Theme.ink3).padding(.bottom, 6)
                    }
                    .padding(.horizontal, 4)
                    HStack(spacing: 4) {
                        ForEach(model.weekDates, id: \.self) { date in
                            let on = Calendar.current.isDate(date, inSameDayAs: model.selectedDate)
                            Button { withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { model.selectedDate = date } } label: {
                                DayCell(date: date, selected: on, busy: busy.contains(dayString(date)))
                                    .font(.mono(14, .semibold))
                                    .background(on ? Theme.cobalt : Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month()))
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .padding(.bottom, 2)
                    Timeline(hourHeight: 38, compact: true)
                        .padding(.top, 8)
                        .padding(14)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 8) {
                        Text("DAY NOTE").font(.mono(10.5, .semibold)).foregroundStyle(Theme.ink3)
                        if let note = model.snapshot.dayNote {
                            MentionFlow(note.body, size: 14)
                        } else {
                            Text("Nothing written for this day.").font(.system(size: 14)).foregroundStyle(Theme.ink3)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 24)
            }
            .background(Theme.canvas)
            .toolbar(.hidden, for: .navigationBar)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today")
    }
}

// MARK: Matrix

/// A 2×2 switcher of quadrant cards over the chosen quadrant's full-width list. Swipe a row to move it,
/// or drag it onto a card.
struct MatrixTab: View {
    @Environment(NookModel.self) var model
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var selected: Quadrant = .do
    @State var targeted: Quadrant?
    @State var moves = 0

    var body: some View {
        let s = model.snapshot
        let tasks = s.matrix[selected] ?? []
        NavigationStack {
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
                            PhoneRowText(title: task.title, sub: meta(task), done: task.isDone)
                        }
                        .listRowBackground(Theme.surface)
                        .contentShape(Rectangle())
                        .draggable(task.id) {
                            Text(task.title).font(.body.weight(.medium)).foregroundStyle(Theme.ink)
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .swipeActions(edge: .trailing) {
                            ForEach(Quadrant.allCases.filter { $0 != selected }.reversed(), id: \.self) { other in
                                Button(other.name) { move([task.id], to: other) }.tint(Theme.q(other))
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
                } header: {
                    HStack {
                        GroupLabel(title: "\(selected.name) · \(Theme.job(selected))", count: nil, id: "matrix.list", color: Theme.q(selected))
                        Spacer()
                        Text("Swipe to move").font(.system(size: 11)).foregroundStyle(Theme.ink3).textCase(nil)
                    }
                }
            }
            .alcoveList()
            .animation(Motion.pick(Motion.move, reduce: reduceMotion), value: tasks)
            .toolbar(.hidden, for: .navigationBar)
            .sensoryFeedback(.impact(weight: .medium), trigger: moves)
            .sensoryFeedback(.selection, trigger: selected)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("matrix")
    }

    func card(_ q: Quadrant, _ s: Snapshot) -> some View {
        let on = selected == q
        let hot = targeted == q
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
            .background(on || hot ? Theme.qTint(q) : Theme.surface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(on || hot ? c.opacity(0.55) : Theme.line, lineWidth: on || hot ? 1.5 : 0.75))
            .scaleEffect(hot && !reduceMotion ? 1.03 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dropDestination(for: String.self) { ids, _ in move(ids, to: q) } isTargeted: { t in
            withAnimation(Motion.snappy) { targeted = t ? q : (targeted == q ? nil : targeted) }
        }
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
    @State var kind: Kind?

    var body: some View {
        let items = model.snapshot.library.filter { kind == nil || $0.kind == kind }
        NavigationStack {
            List {
                Section {
                    PhoneHeader(eyebrow: counted(model.snapshot.library.count, "full copy", "full copies"), title: "Library").bareRow(top: 4)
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
