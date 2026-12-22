import NookKit
import SwiftUI

struct InboxView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        let inbox = model.snapshot.inbox
        let show = { (f: UIState.Filter) in ui.filter == nil || ui.filter == f }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ViewHeader(title: "Inbox", sub: "\(inbox.todo.count + inbox.saved.count) items")
                Summary(inbox: inbox).padding(.bottom, 6)

                if show(.todo) {
                    SectionHeader(title: "To do", count: inbox.todo.count, id: "todo")
                    ForEach(inbox.todo) { TaskRow(item: $0) }
                }
                if show(.saved) {
                    SectionHeader(title: "Saved", count: inbox.saved.count, id: "saved")
                    ForEach(inbox.saved) { SavedRow(item: $0) }
                }
            }
            .frame(maxWidth: 880, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.top, 26)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("inbox")
    }
}

struct ViewHeader: View {
    let title: String
    var sub: String = ""
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(.system(size: 22, weight: .semibold)).tracking(-0.2).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(sub).font(.system(size: 13).monospacedDigit()).foregroundStyle(Theme.ink3)
        }
        .padding(.bottom, 12)
    }
}

/// The summary sentence; each count is a pill that filters the Inbox.
struct Summary: View {
    @Environment(UIState.self) var ui
    let inbox: Inbox

    var body: some View {
        let nt = inbox.doOpen, ns = inbox.saved.count
        FlowLayout(spacing: 5, lineSpacing: 4) {
            words(Date().longDay + ".")
            pill(.todo, "\(nt) \(nt == 1 ? "task" : "tasks")", fg: Theme.qInk(.do), bg: Theme.qTint(.do))
            words("to do today, and")
            pill(.saved, "\(ns) saves", fg: Theme.ink2, bg: Theme.panel3)
            words("to sort.")
        }
        .frame(maxWidth: 620, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("summary")
    }

    @ViewBuilder func words(_ s: String) -> some View {
        ForEach(Array(s.split(separator: " ").enumerated()), id: \.offset) { _, w in
            Text(String(w)).font(.system(size: 19)).foregroundStyle(Theme.ink)
        }
    }

    func pill(_ f: UIState.Filter, _ text: String, fg: Color, bg: Color) -> some View {
        let pressed = ui.filter == f
        return Button {
            ui.filter = pressed ? nil : f
        } label: {
            Text(text).font(.system(size: 15, weight: .semibold).monospacedDigit())
            .foregroundStyle(fg)
            .padding(.horizontal, 11).frame(height: 28)
            .background(bg, in: Capsule())
            .overlay(Capsule().strokeBorder(pressed ? fg : .clear, lineWidth: 2))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pill.\(f.rawValue)")
        .accessibilityLabel(text)
        .accessibilityAddTraits(pressed ? .isSelected : [])
    }
}

struct SectionHeader: View {
    let title: String
    let count: Int
    let id: String
    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.ink2)
                .accessibilityIdentifier("section.\(id)")
            Text("\(count)").font(.system(size: 12.5, weight: .medium).monospacedDigit()).foregroundStyle(Theme.ink3)
                .accessibilityIdentifier("count.\(id)")
            Rectangle().fill(Theme.line).frame(height: 1)
        }
        .padding(.top, 22).padding(.bottom, 8)
    }
}


struct RowShell<Content: View>: View {
    @Environment(UIState.self) var ui
    let id: String?
    @ViewBuilder let content: Content
    @State var hover = false

    var body: some View {
        HStack(spacing: 12) { content }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(background, in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, -10)
            .contentShape(Rectangle())
            .onHover { hover = $0 }
            .onTapGesture {
                guard let id else { return }
                ui.selection = ui.selection == id ? nil : id
            }
    }

    var background: Color {
        if let id, ui.selection == id { return Theme.selectTint }
        return hover ? Theme.panel2 : .clear
    }
}

struct RowText: View {
    let title: String
    let sub: String
    var done = false
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 14, weight: .medium))
                .foregroundStyle(done ? Theme.ink3 : Theme.ink)
                .strikethrough(done, color: Theme.ink3)
                .lineLimit(1)
            if !sub.isEmpty {
                Text(sub).font(.system(size: 12.5)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TaskRow: View {
    @Environment(NookModel.self) var model
    let item: Item
    var body: some View {
        RowShell(id: item.id) {
            RingCheck(item: item) { model.toggleDone(item) }
            RowText(title: item.title, sub: item.subtitle, done: item.isDone)
            if let q = item.quadrant { TagChip(text: q.name, quadrant: q) }
            ForEach(item.tags, id: \.self) { TagChip(text: "#\($0)") }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task.\(item.title)")
    }
}

struct SavedRow: View {
    let item: Item
    var body: some View {
        RowShell(id: item.id) {
            KindWell(kind: item.kind)
            RowText(title: item.title, sub: item.subtitle.isEmpty ? item.kind.rawValue.capitalized : item.subtitle)
            ForEach(item.tags, id: \.self) { TagChip(text: "#\($0)") }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("saved.\(item.title)")
    }
}
