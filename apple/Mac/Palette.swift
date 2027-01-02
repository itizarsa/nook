import NookKit
import SwiftUI

/// ⌘K finds or creates: screens, tags and items (title matches first, then body). ↑↓ choose, ↵ opens. When no item
/// is titled exactly as typed, the last row creates a note with that title; ⌘↵ creates it whatever is selected.
/// Quick captures to the Inbox go through the capture bar instead.
struct Palette: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @State var text = ""
    @State var index = 0
    @FocusState var focused: Bool

    enum Option: Hashable {
        case screen(UIState.Screen)
        case command(Command)
        case tag(TagCount)
        case item(Item)
        case create(String)
    }

    /// Actions the palette runs, found by their title.
    enum Command: String, CaseIterable {
        case moveSavedOut = "Move saved out of Inbox"
        case sync = "Sync now"
        var icon: String { self == .sync ? "arrow.triangle.2.circlepath" : "tray.and.arrow.up" }
    }

    var query: String { text.trimmingCharacters(in: .whitespaces) }

    func available(_ c: Command) -> Bool {
        switch c {
        case .moveSavedOut: !model.snapshot.inbox.saved.isEmpty
        case .sync: model.connected
        }
    }

    var options: [Option] {
        let q = query
        guard !q.isEmpty else { return model.search("", limit: 8).map(Option.item) }
        let screens = UIState.Screen.main.filter { $0.title.localizedStandardContains(q) || $0.oldName?.localizedStandardContains(q) == true }.map(Option.screen)
        let commands = Command.allCases.filter { available($0) && $0.rawValue.localizedStandardContains(q) }.map(Option.command)
        let bare = q.hasPrefix("#") ? String(q.dropFirst()) : q
        let tags = bare.isEmpty ? [] : model.snapshot.tags.filter { $0.name.localizedStandardContains(bare) }.prefix(4).map(Option.tag)
        let found = model.search(q, limit: 40)
        let items = Self.rank(found, q).prefix(8).map(Option.item)
        let exact = found.contains { $0.title.compare(q, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        return screens + commands + tags + items + (exact ? [] : [.create(q)])
    }

    /// Title matches before body-only matches; each keeps its newest-first order.
    static func rank(_ items: [Item], _ q: String) -> [Item] {
        items.filter { $0.title.localizedStandardContains(q) } + items.filter { !$0.title.localizedStandardContains(q) }
    }

    var body: some View {
        let opts = options
        ZStack(alignment: .top) {
            Color.black.opacity(0.18).ignoresSafeArea()
                .onTapGesture { close() }
                .transition(.opacity)
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.ink3)
                    TextField("Search, or create a note", text: $text)
                        .textFieldStyle(.plain).font(.system(size: 18)).foregroundStyle(Theme.ink)
                        .focused($focused)
                        .onSubmit { run(opts.indices.contains(index) ? opts[index] : nil) }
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
                    ForEach(Array(opts.enumerated()), id: \.offset) { i, opt in
                        if let h = heading(at: i, in: opts) { heading(h) }
                        row(opt, selected: i == index).clickable().onTapGesture { run(opt) }
                    }
                    if opts.isEmpty {
                        Text("Nothing yet. Type to search, or to name a new note.").font(.system(size: 13)).foregroundStyle(Theme.ink3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10).padding(.vertical, 8)
                    }
                }
                .padding(6)
                Rectangle().fill(Theme.line).frame(height: 1)
                HStack(spacing: 16) {
                    hint("↑↓", "choose")
                    hint("↵", "open")
                    hint("⌘↵", "create note")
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
            Button("Create note") { run(query.isEmpty ? nil : .create(query)) }
                .keyboardShortcut(.return, modifiers: .command)
                .opacity(0).frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
        // After this frame, so the list under it has let go of the keys.
        .onAppear { DispatchQueue.main.async { focused = true } }
    }

    /// A group's heading before its first row.
    func heading(at i: Int, in opts: [Option]) -> String? {
        func group(_ o: Option) -> String {
            switch o {
            case .screen: "Go to"
            case .command: "Actions"
            case .tag: "Tags"
            case .item: query.isEmpty ? "Recent" : "Matches"
            case .create: "Create"
            }
        }
        return i == 0 || group(opts[i - 1]) != group(opts[i]) ? group(opts[i]) : nil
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
        let (icon, label, kind): (String, String, String) = switch opt {
        case .screen(let s): (s.symbol, s.title, "Screen")
        case .command(let c): (c.icon, c.rawValue, c == .moveSavedOut ? counted(model.snapshot.inbox.saved.count, "item") : "⌘R")
        case .tag(let t): ("number", t.name, counted(t.count, "item"))
        case .item(let item): (Theme.symbol(item.kind), item.title, item.quadrant?.name ?? (item.isNoteLike ? "Note" : item.kind.rawValue.capitalized))
        case .create(let q): ("square.and.pencil", "Create note “\(q)”", "Notes")
        }
        HStack(spacing: 10) {
            if case .item(let item) = opt, let quad = item.quadrant {
                QuadrantGlyph(quadrant: quad, done: item.isDone, size: 15).frame(width: 18)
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
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("palette.row.\(label)")
    }

    func run(_ opt: Option?) {
        switch opt {
        case .item(let item)?:
            close()
            withAnimation(Motion.snappy) { ui.show(item.id, model: model) }
        case .screen(let s)?:
            close()
            withAnimation(Motion.snappy) { ui.screen = s }
        case .command(.moveSavedOut)?:
            close()
            ui.moveAllSavedOut(model: model)
        case .command(.sync)?:
            close()
            Task { await model.syncNow() }
        case .tag(let t)?:
            close()
            ui.openTag(t.name)
        case .create(let q)?:
            guard !q.isEmpty, let id = model.newNote() else { return }
            model.edit(id, title: q, body: "")
            close()
            withAnimation(Motion.snappy) {
                ui.screen = .notes
                ui.page = id
            }
            ui.toast("Note created")
        case nil:
            return
        }
    }

    func close() { ui.paletteOpen = false }
}

extension UIState.Screen {
    /// A name the screen used to have, which still finds it in ⌘K.
    var oldName: String? { self == .matrix ? "Matrix" : nil }

    var symbol: String {
        switch self {
        case .inbox: "tray"
        case .scratchpad: "square.and.pencil"
        case .matrix: "checklist"
        case .notes: "doc.text"
        case .library: "books.vertical"
        case .tag: "number"
        }
    }
}
