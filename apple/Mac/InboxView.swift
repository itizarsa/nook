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
                HStack(spacing: 12) {
                    ScopeBar(inbox: inbox)
                    Spacer(minLength: 12)
                    LoadReadout(inbox: inbox)
                }
                .padding(.bottom, 18)

                if show(.todo) {
                    SectionRule(title: "To do", count: inbox.todo.count, id: "todo").padding(.bottom, 8)
                    VStack(spacing: 2) {
                        ForEach(inbox.todo) { TaskRow(item: $0) }
                        if inbox.todo.isEmpty { EmptyRow("No tasks. Capture one with ⌘K, or ⌘↵ to drop it straight into Do.") }
                    }
                    .padding(.bottom, 22)
                }
                if show(.saved) {
                    SectionRule(title: "Saved", count: inbox.saved.count, id: "saved").padding(.bottom, 8)
                    VStack(spacing: 2) {
                        ForEach(inbox.saved) { SavedRow(item: $0) }
                        if inbox.saved.isEmpty { EmptyRow("Nothing saved. Links, images and text you share in land here.") }
                    }
                }
            }
            .animation(Motion.pick(Motion.move, reduce: reduceMotion), value: inbox)
            .animation(Motion.pick(Motion.snappy, reduce: reduceMotion), value: ui.filter)
            .frame(maxWidth: 900, alignment: .leading)
            .padding(.horizontal, 26).padding(.top, 20).padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("inbox")
        .sidePanel(ui.inspectorShown) {
            if let id = ui.selection, let item = model.item(id) {
                DetailPanel(item: item)
            } else {
                TodayPanel()
            }
        }
    }
}

/// All / To do / Saved, with open counts in SF Mono.
struct ScopeBar: View {
    @Environment(UIState.self) var ui
    let inbox: Inbox
    @Namespace var ns

    var body: some View {
        let todo = inbox.todo.filter { !$0.isDone }.count
        HStack(spacing: 2) {
            segment(nil, "All", todo + inbox.saved.count)
            segment(.todo, "To do", todo)
            segment(.saved, "Saved", inbox.saved.count)
        }
        .padding(3)
        .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
        .buttonStyle(.plain)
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
                let n = inbox.todo.filter { $0.quadrant == q && !$0.isDone }.count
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
    @Environment(UIState.self) var ui
    let id: String?
    var vertical: CGFloat = 8
    /// Runs when the row opens (a link also opens in the browser).
    var onOpen: (() -> Void)? = nil
    @ViewBuilder let content: Content
    @State var hover = false

    var body: some View {
        let selected = id != nil && (ui.selection == id || ui.highlight == id)
        HStack(spacing: 12) { content }
            .padding(.horizontal, 10).padding(.vertical, vertical)
            .background(selected ? Theme.cobaltTint : (hover ? Theme.subtle.opacity(0.6) : .clear), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(selected ? Theme.cobalt.opacity(0.28) : .clear, lineWidth: 1))
            .contentShape(Rectangle())
            .onHover { hover = $0 }
            .onTapGesture {
                guard let id else { return }
                withAnimation(Motion.snappy) {
                    ui.highlight = nil
                    ui.selection = ui.selection == id ? nil : id
                    if ui.selection != nil { ui.inspectorShown = true }
                }
                if ui.selection == id { onOpen?() }
            }
    }
}

struct RowText: View {
    let title: String
    let sub: String
    var done = false
    var linked = false
    var agent = false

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
                HStack(spacing: 6) {
                    if agent { Circle().fill(Theme.live).frame(width: 5.5, height: 5.5) }
                    Text(sub).font(.system(size: 12)).foregroundStyle(Theme.ink3).lineLimit(1)
                }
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
            if let b = model.block(for: item) { TimeChip(text: hourText(b.startMin), quadrant: q) }
            ForEach(item.tags, id: \.self) { TagChip(text: "#\($0)") }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task.\(item.title)")
    }
}

struct SavedRow: View {
    let item: Item
    var body: some View {
        RowShell(id: item.id, vertical: 7, onOpen: { openInBrowser(item) }) {
            KindThumb(item: item)
            RowText(title: item.title, sub: item.subtitle.isEmpty ? libraryMeta(item) : item.subtitle, agent: item.capturedByAgent)
            ForEach(item.tags, id: \.self) { TagChip(text: "#\($0)") }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("saved.\(item.title)")
    }
}

/// A link item opens in the browser as well as in the detail panel.
@MainActor func openInBrowser(_ item: Item) {
    guard item.kind == .link, let url = item.url.flatMap(URL.init(string:)), ["http", "https"].contains(url.scheme?.lowercased()) else { return }
    openExternally(url)
}

/// Opens `url` in its default app. Under `-uitest` it only logs, so UI tests and automation never open the browser.
@MainActor @discardableResult func openExternally(_ url: URL) -> Bool {
    if ProcessInfo.processInfo.arguments.contains("-uitest") {
        NSLog("-uitest: not opening %@", url.absoluteString)
        return true
    }
    return NSWorkspace.shared.open(url)
}
