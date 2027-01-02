import NookKit
import SwiftUI

struct InboxView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        @Bindable var ui = ui
        let inbox = model.snapshot.inbox
        let show = { (f: UIState.Filter) in ui.filter == nil || ui.filter == f }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if ui.filter != .saved { TodayCard().padding(.bottom, 24) }
                if show(.todo) {
                    SectionRule(title: "To do", count: inbox.todo.count, id: "todo").padding(.bottom, 8)
                    VStack(spacing: 2) {
                        ForEach(inbox.todo) { TaskRow(item: $0) }
                        if inbox.todo.isEmpty { EmptyRow("No tasks. Press ⌘N to capture one; add !do to drop it straight into Do.") }
                    }
                    .padding(.bottom, 22)
                    CompletedSection(tasks: inbox.completed, inboxOnly: true).padding(.bottom, 22)
                }
                if show(.saved) {
                    HStack(spacing: 8) {
                        SectionRule(title: "Saved", count: inbox.saved.count, id: "saved")
                        if !inbox.saved.isEmpty {
                            Button("Move all out") { ui.moveAllSavedOut(model: model) }
                                .buttonStyle(.plain).clickable()
                                .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.cobalt)
                                .help("Move every saved item out of the Inbox")
                                .accessibilityIdentifier("saved.moveAll")
                        }
                    }
                    .padding(.bottom, 8)
                    VStack(spacing: 2) {
                        ForEach(inbox.saved) { SavedRow(item: $0) }
                        if inbox.saved.isEmpty { EmptyRow("Nothing saved. Links, images and text you share in land here.") }
                    }
                }
            }
            .animation(Motion.pick(Motion.move, reduce: reduceMotion), value: inbox)
            .animation(Motion.pick(Motion.snappy, reduce: reduceMotion), value: ui.filter)
            .frame(maxWidth: 920, alignment: .leading)
            .padding(.horizontal, 32).padding(.top, 22).padding(.bottom, 60)
            .frame(maxWidth: .infinity)
        }
        .rowKeys((show(.todo) ? inbox.todo.map(\.id) : []) + (show(.saved) ? inbox.saved.map(\.id) : []), ui: ui)
        .background {
            // esc clears a multi-selection, as a key equivalent so it works wherever the keys are.
            if !ui.picked.isEmpty && !ui.keysTaken {
                Button("Clear selection") { withAnimation(Motion.snappy) { ui.clearPicked() } }
                    .keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
            }
        }
        .accessibilityIdentifier("inbox")
    }
}

/// All / To do / Saved, with open counts in SF Mono.
struct ScopeBar: View {
    @Environment(UIState.self) var ui
    let inbox: Inbox
    @Namespace var ns

    var body: some View {
        let todo = inbox.todo.count
        HStack(spacing: 2) {
            segment(nil, "All", todo + inbox.saved.count)
            segment(.todo, "To do", todo)
            segment(.saved, "Saved", inbox.saved.count)
        }
        .padding(3)
        .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .fixedSize()
    }

    func segment(_ f: UIState.Filter?, _ label: String, _ count: Int) -> some View {
        let on = ui.filter == f
        return Button { withAnimation(Motion.snappy) { ui.filter = f } } label: {
            HStack(spacing: 5) {
                Text(label).font(.system(size: 12.5, weight: on ? .semibold : .medium)).foregroundStyle(on ? Theme.ink : Theme.ink2)
                Text("\(count)").font(.mono(11)).foregroundStyle(on ? Theme.cobalt : Theme.ink3).contentTransition(.numericText())
            }
            .padding(.horizontal, 10).frame(height: 24)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.surface)
                        .shadow(color: .black.opacity(0.06), radius: 1.5, y: 1)
                        .matchedGeometryEffect(id: "scope", in: ns)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .accessibilityLabel("\(label) \(count)")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("scope.\(f?.rawValue ?? "all")")
    }
}

/// "◉ 3 Do  ◒ 1 Plan  ↗ 1 Del": open Inbox tasks by quadrant.
struct LoadReadout: View {
    let inbox: Inbox
    var body: some View {
        HStack(spacing: 10) {
            ForEach(Quadrant.allCases, id: \.self) { q in
                let n = inbox.todo.filter { $0.quadrant == q }.count
                if n > 0 {
                    HStack(spacing: 5) {
                        QuadrantGlyph(quadrant: q, size: 11)
                        Text("\(n) \(Theme.shortName(q))").font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.ink2)
                            .contentTransition(.numericText())
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(n) \(Theme.shortName(q))")
                    .accessibilityIdentifier("load.\(q.rawValue)")
                }
            }
        }
    }
}

struct RowShell<Content: View>: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let id: String?
    var vertical: CGFloat = 8
    @ViewBuilder let content: Content
    @State var hover = false

    var body: some View {
        let selected = id.map { ui.selection == $0 || ui.picked.contains($0) || (ui.picked.isEmpty && ui.highlight == $0) } ?? false
        HStack(spacing: 12) { content }
            .padding(.horizontal, 10).padding(.vertical, vertical)
            .background(selected ? Theme.cobaltTint : (hover ? Theme.subtle.opacity(0.6) : .clear), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(selected ? Theme.cobalt.opacity(0.28) : .clear, lineWidth: 1))
            .contentShape(Rectangle())
            .onHover { hover = $0 }
            .clickable()
            .onTapGesture {
                guard let id else { return }
                let flags = NSApp.currentEvent?.modifierFlags ?? []
                if ui.picks(flags) {
                    withAnimation(Motion.snappy) { ui.pick(id, range: flags.contains(.shift), in: ui.listIDs(model)) }
                    return
                }
                withAnimation(Motion.snappy) {
                    ui.clearPicked()
                    ui.highlight = id
                    ui.selection = ui.selection == id ? nil : id
                }
            }
    }
}

struct RowText: View {
    let title: String
    let sub: String
    var done = false
    var linked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(done ? Theme.ink3 : Theme.ink)
                    .strikethrough(done, color: Theme.ink3)
                    .lineLimit(1)
                if linked {
                    Image(systemName: "link").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Theme.cobalt)
                        .accessibilityLabel("Has backlinks")
                }
            }
            if !sub.isEmpty {
                Text(sub).font(.system(size: 12)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TaskRow: View {
    @Environment(NookModel.self) var model
    let item: Item

    var body: some View {
        let q = item.quadrant ?? .drop
        RowShell(id: item.id) {
            TaskCheck(item: item) { model.toggleDone(item) }
            RowText(title: item.title, sub: model.taskMeta(item), done: item.isDone, linked: !model.backlinks(item.id).isEmpty)
            if let b = model.snapshot.scheduled[item.id] {
                TimeChip(text: Calendar.current.isDateInToday(startDate(b)) ? hourText(b.startMin) : scheduleText(b), quadrant: q)
            }
            ForEach(item.tags, id: \.self) { TagChip(tag: $0) }
        }
        .itemMenu(item)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task.\(item.title)")
    }
}

/// A saved item: its picture, its title over where it came from and its note, then up to two tags and when it was saved.
struct SavedRow: View {
    @Environment(NookModel.self) var model
    let item: Item
    var body: some View {
        RowShell(id: item.id, vertical: 7) {
            KindThumb(item: item)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayTitle).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                SourceLine(item: item)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(item.tags.prefix(2), id: \.self) { TagChip(tag: $0) }
            Text(model.isFetching && item.awaitsPreview ? "Now" : savedDate(item))
                .font(.mono(11.5)).foregroundStyle(Theme.ink3).lineLimit(1)
                .frame(minWidth: 46, alignment: .trailing)
        }
        .itemMenu(item)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("saved.\(item.title)")
    }
}

/// Opens `url` in its default app. Under `-uitest` it only logs, so UI tests and automation never open the browser.
@MainActor @discardableResult func openExternally(_ url: URL) -> Bool {
    if ProcessInfo.processInfo.arguments.contains("-uitest") {
        NSLog("-uitest: not opening %@", url.absoluteString)
        return true
    }
    return NSWorkspace.shared.open(url)
}
