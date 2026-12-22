import NookKit
import SwiftUI

struct TodayTab: View {
    @Environment(NookModel.self) var model

    var body: some View {
        let s = model.snapshot
        NavigationStack {
            List {
                Section {
                    ForEach(s.blocks) { block in
                        let item = block.itemId.flatMap { s.blockItems[$0] }
                        HStack(spacing: 12) {
                            Text(hourText(block.startMin)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.iosSecondary)
                                .frame(width: 48, alignment: .leading)
                            RoundedRectangle(cornerRadius: 2).fill(color(item)).frame(width: 4)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(block.title)
                                Text("\(hourText(block.startMin))–\(hourText(block.endMin))").font(.footnote.monospacedDigit()).foregroundStyle(Theme.iosSecondary)
                            }
                        }
                    }
                } header: { Text(model.selectedDate.longDay) }
                if let note = s.dayNote {
                    Section("Day note") { Text(mentionText(note.body)).tint(Theme.planBase) }
                }
            }
            .navigationTitle("Today")
        }
    }

    func color(_ item: Item?) -> Color {
        guard let item else { return Theme.line }
        if item.kind == .question { return Theme.agentInk }
        return item.quadrant.map(Theme.qBase) ?? Theme.line
    }
}

struct MatrixTab: View {
    @Environment(NookModel.self) var model

    var body: some View {
        let s = model.snapshot
        NavigationStack {
            List {
                ForEach(Quadrant.allCases, id: \.self) { q in
                    Section {
                        ForEach(s.matrix[q] ?? []) { task in
                            HStack(spacing: 12) {
                                RingCheck(item: task, size: 22) { model.toggleDone(task) }
                                Text(task.title).foregroundStyle(task.isDone ? Theme.ink3 : Theme.ink).strikethrough(task.isDone)
                            }
                            .swipeActions {
                                ForEach(Quadrant.allCases.filter { $0 != q }, id: \.self) { other in
                                    Button(other.name) { model.setQuadrant(task.id, other) }.tint(Theme.qBase(other))
                                }
                            }
                        }
                    } header: {
                        HStack(spacing: 6) {
                            Circle().strokeBorder(Theme.qBase(q), lineWidth: 2).frame(width: 12, height: 12)
                            Text("\(q.name) · \(s.openCount(q))").accessibilityIdentifier("matrix.count.\(q.rawValue)")
                        }
                    }
                }
            }
            .navigationTitle("Matrix")
        }
    }
}

struct LibraryTab: View {
    @Environment(NookModel.self) var model
    @State var kind: Kind?

    var body: some View {
        let items = model.snapshot.library.filter { kind == nil || $0.kind == kind }
        NavigationStack {
            List {
                Picker("Kind", selection: $kind) {
                    Text("All").tag(Kind?.none)
                    Text("Links").tag(Kind?.some(.link))
                    Text("Images").tag(Kind?.some(.image))
                    Text("Videos").tag(Kind?.some(.video))
                    Text("Text").tag(Kind?.some(.text))
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                ForEach(items) { item in
                    HStack(spacing: 12) {
                        KindWell(kind: item.kind)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).lineLimit(2)
                            Text(item.meta["siteName"]?.stringValue ?? item.kind.rawValue).font(.footnote).foregroundStyle(Theme.iosSecondary)
                        }
                    }
                }
            }
            .navigationTitle("Library")
        }
    }
}
