import NookKit
import SwiftUI

struct TodayScreen: View {
    @Environment(NookModel.self) var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ViewHeader(title: "Today", sub: model.selectedDate.longDay)
                DateStrip().frame(maxWidth: 520).padding(.bottom, 18)
                HStack(alignment: .top, spacing: 32) {
                    BlockGrid(from: 8, to: 19, hourHeight: 48).frame(minWidth: 260)
                    DayNote(note: model.snapshot.dayNote).frame(minWidth: 240, maxWidth: 340)
                }
            }
            .padding(.horizontal, 32).padding(.top, 26).padding(.bottom, 40)
            .frame(maxWidth: 1100, alignment: .leading)
        }
    }
}

struct MatrixView: View {
    @Environment(NookModel.self) var model

    var body: some View {
        let s = model.snapshot
        let open = Quadrant.allCases.reduce(0) { $0 + s.openCount($1) }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ViewHeader(title: "Matrix", sub: "\(open) open tasks")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(Quadrant.allCases, id: \.self) { q in
                        QuadrantSection(quadrant: q, tasks: s.matrix[q] ?? [], open: s.openCount(q))
                    }
                }
            }
            .padding(.horizontal, 32).padding(.top, 26).padding(.bottom, 40)
            .frame(maxWidth: 1100, alignment: .leading)
        }
        .accessibilityIdentifier("matrix")
    }
}

struct QuadrantSection: View {
    @Environment(NookModel.self) var model
    let quadrant: Quadrant
    let tasks: [Item]
    let open: Int
    @State var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Circle().strokeBorder(Theme.qBase(quadrant), lineWidth: 2).frame(width: 14, height: 14)
                Text(quadrant.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                Text("\(open)").font(.system(size: 12.5, weight: .medium).monospacedDigit()).foregroundStyle(Theme.ink3)
                    .accessibilityIdentifier("matrix.count.\(quadrant.rawValue)")
            }
            Text(quadrant.why).font(.system(size: 12.5)).foregroundStyle(Theme.ink3).padding(.bottom, 6)
            ForEach(tasks) { task in
                HStack(spacing: 12) {
                    RingCheck(item: task) { model.toggleDone(task) }
                    RowText(title: task.title, sub: "", done: task.isDone)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
                .draggable(task.id)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 260, alignment: .topLeading)
        .background(
            LinearGradient(colors: [Theme.qTint(quadrant), Theme.panel], startPoint: .top, endPoint: .init(x: 0.5, y: 0.45)),
            in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(targeted ? Theme.qBase(quadrant) : Theme.line, lineWidth: targeted ? 2 : 1))
        .dropDestination(for: String.self) { ids, _ in
            for id in ids { model.setQuadrant(id, quadrant) }
            return !ids.isEmpty
        } isTargeted: { targeted = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quadrant.\(quadrant.rawValue)")
    }
}

struct NotesView: View {
    @Environment(NookModel.self) var model
    @State var selected: String?

    var body: some View {
        let notes = model.snapshot.notes
        let current = notes.first { $0.id == selected } ?? notes.first
        VStack(alignment: .leading, spacing: 0) {
            ViewHeader(title: "Notes", sub: "\(notes.count) notes")
            HStack(alignment: .top, spacing: 24) {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(notes) { note in
                            Button { selected = note.id } label: {
                                RowText(title: note.title, sub: "\(whenText(note.updatedAt)) · \(note.body.prefix(60))")
                                    .padding(.horizontal, 10).padding(.vertical, 6).frame(minHeight: 44)
                                    .background(note.id == current?.id ? Theme.selectTint : .clear, in: RoundedRectangle(cornerRadius: 10))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(width: 260)
                ScrollView {
                    if let current {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(current.title).font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.ink)
                            Text(mentionText(current.body)).font(.system(size: 14)).foregroundStyle(Theme.ink).lineSpacing(5)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding(.horizontal, 32).padding(.top, 26).padding(.bottom, 20)
        .frame(maxWidth: 1100, alignment: .leading)
    }
}

struct LibraryView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        @Bindable var ui = ui
        let items = model.snapshot.library.filter { ui.libraryKind == nil || $0.kind == ui.libraryKind }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ViewHeader(title: "Library", sub: "Full copies of everything you share in")
                Picker("Kind", selection: $ui.libraryKind) {
                    Text("All").tag(Kind?.none)
                    Text("Links").tag(Kind?.some(.link))
                    Text("Images").tag(Kind?.some(.image))
                    Text("Videos").tag(Kind?.some(.video))
                    Text("Text").tag(Kind?.some(.text))
                }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 380).padding(.bottom, 18)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 14)], spacing: 14) {
                    ForEach(items) { LibraryCard(item: $0) }
                }
            }
            .padding(.horizontal, 32).padding(.top, 26).padding(.bottom, 40)
            .frame(maxWidth: 1100, alignment: .leading)
        }
    }
}

struct LibraryCard: View {
    let item: Item
    @State var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Theme.panel2
                if item.kind == .link || item.kind == .text {
                    VStack(alignment: .leading, spacing: 6) {
                        if item.kind == .link {
                            Label(item.meta["siteName"]?.stringValue ?? "link", systemImage: "link")
                                .font(.system(size: 11.5)).foregroundStyle(Theme.ink3)
                        }
                        Text(item.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.ink).lineLimit(4)
                    }
                    .padding(12)
                } else {
                    Image(systemName: Theme.symbol(item.kind)).font(.system(size: 28)).foregroundStyle(Theme.ink3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(height: 120)
            VStack(alignment: .leading, spacing: 2) {
                if item.kind == .image || item.kind == .video {
                    Text(item.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                }
                Text("\(item.kind.rawValue) · \(item.subtitle.isEmpty ? (item.meta["siteName"]?.stringValue ?? "") : item.subtitle)")
                    .font(.system(size: 12)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
            .padding(10)
        }
        .background(Theme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
        .shadow(color: .black.opacity(hover ? 0.25 : 0), radius: 9, y: 6)
        .offset(y: hover ? -1 : 0)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}
