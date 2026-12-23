import NookKit
import SwiftUI

/// ⌘K: "Search, or capture anything". ↵ captures to the Inbox, ⌘↵ adds a task in Do.
struct Palette: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @State var text = ""
    @State var index = 0
    @FocusState var focused: Bool

    enum Option: Hashable {
        case capture, task
        case item(Item)
    }

    var options: [Option] {
        let q = text.trimmingCharacters(in: .whitespaces)
        let hits = model.search(q).map(Option.item)
        return q.isEmpty ? hits : [.capture, .task] + hits
    }

    var body: some View {
        let q = text.trimmingCharacters(in: .whitespaces)
        let opts = options
        ZStack(alignment: .top) {
            Color.black.opacity(0.18).ignoresSafeArea()
                .onTapGesture { close() }
                .transition(.opacity)
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.ink3)
                    TextField("Search, or capture anything", text: $text)
                        .textFieldStyle(.plain).font(.system(size: 18)).foregroundStyle(Theme.ink)
                        .focused($focused)
                        .onSubmit { run(opts.indices.contains(index) ? opts[index] : nil, asTask: false) }
                        .onChange(of: text) { index = 0 }
                        .onKeyPress(.downArrow) { index = min(opts.count - 1, index + 1); return .handled }
                        .onKeyPress(.upArrow) { index = max(0, index - 1); return .handled }
                        .onExitCommand { close() }
                        .accessibilityIdentifier("palette.input")
                    Keycap(text: "esc")
                }
                .padding(.horizontal, 18).frame(height: 58)
                Rectangle().fill(Theme.line).frame(height: 1)
                VStack(alignment: .leading, spacing: 0) {
                    if !q.isEmpty { heading("Capture") }
                    ForEach(Array(opts.enumerated()), id: \.offset) { i, opt in
                        if case .item = opt, i == (q.isEmpty ? 0 : 2) { heading(q.isEmpty ? "Recent" : "Matches") }
                        row(opt, selected: i == index).onTapGesture { run(opt, asTask: false) }
                    }
                    if opts.isEmpty {
                        Text("Nothing captured yet. Type to capture.").font(.system(size: 13)).foregroundStyle(Theme.ink3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10).padding(.vertical, 8)
                    }
                    if opts.count <= 2 && !q.isEmpty {
                        Text("Nothing matches. Press ↵ to capture it.").font(.system(size: 13)).foregroundStyle(Theme.ink3)
                            .padding(.horizontal, 10).padding(.vertical, 8)
                    }
                }
                .padding(6)
                Rectangle().fill(Theme.line).frame(height: 1)
                HStack(spacing: 16) {
                    hint("↵", "capture to Inbox")
                    hint("⌘↵", "capture as task in Do")
                    hint("↑↓", "move")
                    Spacer()
                }
                .padding(.horizontal, 18).frame(height: 40)
                .background(Theme.canvas.opacity(0.75))
            }
            .frame(width: 640)
            .background(VisualEffect().overlay(Theme.surface.opacity(0.86)))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.strongLine.opacity(0.6), lineWidth: 1))
            .shadow(color: .black.opacity(0.28), radius: 30, y: 18)
            .padding(.top, 90)
            .transition(.scale(scale: 0.97, anchor: .top).combined(with: .opacity))

            // ⌘↵ is a key equivalent, which the window sees before the text field does.
            Button("Capture as task") { run(.task, asTask: true) }
                .keyboardShortcut(.return, modifiers: .command)
                .opacity(0).frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
        .onAppear { focused = true }
    }

    func heading(_ s: String) -> some View {
        Text(s.uppercased()).font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.ink3)
            .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 4)
    }

    func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            Keycap(text: key)
            Text(label)
        }
        .font(.system(size: 12)).foregroundStyle(Theme.ink3)
    }

    @ViewBuilder func row(_ opt: Option, selected: Bool) -> some View {
        let q = text.trimmingCharacters(in: .whitespaces)
        let (icon, label, kind): (String, String, String) = switch opt {
        case .capture: ("plus", "Capture “\(q)”", "↵ Inbox")
        case .task: ("checkmark.circle", "Add “\(q)” as a task", "⌘↵ Do")
        case .item(let item): (Theme.symbol(item.kind), item.title, item.quadrant?.name ?? item.kind.rawValue.capitalized)
        }
        HStack(spacing: 10) {
            if case .item(let item) = opt, let quad = item.quadrant {
                QuadrantGlyph(quadrant: quad, done: item.isDone, size: 15).frame(width: 18)
            } else if case .task = opt {
                QuadrantGlyph(quadrant: .do, size: 15).frame(width: 18)
            } else {
                Image(systemName: icon).frame(width: 18).foregroundStyle(selected ? Theme.cobalt : Theme.ink2)
            }
            Text(label).foregroundStyle(Theme.ink).lineLimit(1)
            Spacer()
            Text(kind).font(.system(size: 12)).foregroundStyle(Theme.ink3)
        }
        .font(.system(size: 13.5, weight: .medium))
        .padding(.horizontal, 10).frame(height: 36)
        .background(selected ? Theme.cobaltTint : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
    }

    func run(_ opt: Option?, asTask: Bool) {
        let q = text.trimmingCharacters(in: .whitespaces)
        switch opt {
        case .item(let item)? where !asTask:
            close()
            ui.screen = item.kind == .note && item.inboxAt == nil ? .notes : .inbox
            if ui.screen == .inbox { ui.selection = item.id }
        default:
            guard !q.isEmpty else { return }
            let task = asTask || opt == .task
            model.capture(q, asTask: task)
            close()
            ui.screen = .inbox
            ui.toast(task ? "Added to Do" : "Captured to Inbox")
        }
    }

    func close() { ui.paletteOpen = false }
}
