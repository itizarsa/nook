import AppKit
import NookKit
import SwiftUI

/// A title edited in place. Saves on ↵ and when focus leaves.
struct EditableTitle: View {
    @Environment(NookModel.self) var model
    let item: Item
    var size: CGFloat = 17
    @State var text = ""
    @FocusState var focused: Bool

    var body: some View {
        TextField("Title", text: $text, axis: .vertical)
            .textFieldStyle(.plain)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .focused($focused)
            .onSubmit { save(); focused = false }
            .onChange(of: focused) { if !focused { save() } }
            .onAppear { text = item.title }
            .onChange(of: item.title) { if !focused { text = item.title } }
            .onDisappear { save() }
    }

    func save() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { text = item.title } else if t != item.title { model.edit(item.id, title: t, body: item.body) }
    }
}

/// Rendered text that turns into an editor on click. Saves when focus leaves or on esc.
struct ClickToEdit<Rendered: View>: View {
    let text: String
    let placeholder: String
    var size: CGFloat = 13.5
    /// The click target and editor fill at least this height, so a click anywhere below the text edits.
    var minHeight: CGFloat = 0
    let save: (String) -> Void
    @ViewBuilder let rendered: Rendered
    @State var editing = false
    @State var draft = ""
    @FocusState var focused: Bool

    var body: some View {
        Group {
            if editing {
                TextEditor(text: $draft)
                    .font(.system(size: size))
                    .foregroundStyle(Theme.ink)
                    .scrollContentBackground(.hidden)
                    .scrollDisabled(true)
                    .frame(minHeight: max(size * 6, minHeight), alignment: .topLeading)
                    .padding(.horizontal, -5)
                    .focused($focused)
                    .onExitCommand { focused = false }
                    .onChange(of: focused) { if !focused { finish() } }
                    .onDisappear { if editing { finish() } }
            } else {
                Group {
                    if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(placeholder).font(.system(size: size)).foregroundStyle(Theme.ink3)
                    } else {
                        rendered
                    }
                }
                .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
                .contentShape(Rectangle())
                .onTapGesture { start() }
                .help("Click to edit")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func start() {
        draft = text
        editing = true
        DispatchQueue.main.async { focused = true }
    }

    func finish() {
        editing = false
        if draft != text { save(draft) }
    }
}

/// The right-click menu for any item: open, copy, done, quadrant, Inbox and delete.
struct ItemMenu: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item
    var showOpen = true

    var body: some View {
        if showOpen { Button("Open") { withAnimation(Motion.snappy) { ui.selection = item.id; ui.inspectorShown = true } } }
        if item.kind == .link, let url = item.url.flatMap(URL.init(string:)) {
            Button("Open in Browser") { openExternally(url) }
            Button("Copy Link") { copy(url.absoluteString) }
        }
        Button("Copy Text") { copy(item.body.isEmpty ? item.title : "\(item.title)\n\n\(item.body)") }
        if item.kind == .task {
            Divider()
            Button(item.isDone ? "Mark as Not Done" : "Mark as Done") { model.toggleDone(item) }
            Menu("Move to") {
                ForEach(Quadrant.allCases.filter { $0 != item.quadrant }, id: \.self) { q in
                    Button(q.name) { withAnimation(Motion.land) { model.setQuadrant(item.id, q) } }
                }
            }
        }
        if item.inboxAt != nil {
            Button("Move out of Inbox") { model.file(item.id); ui.toast("Moved out of Inbox") }
        }
        Divider()
        Button("Delete", role: .destructive) {
            if ui.selection == item.id { ui.selection = nil }
            model.delete(item.id)
            ui.toast("Deleted")
        }
    }

    func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
        ui.toast("Copied")
    }
}

/// An inline field that adds an item on ↵: a quadrant's task, or a task on the selected day.
struct AddField: View {
    let prompt: String
    var id: String
    let add: (String) -> Void
    @State var text = ""
    @FocusState var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus").font(.system(size: 11, weight: .semibold)).foregroundStyle(focused ? Theme.cobalt : Theme.ink3)
                .frame(width: 15)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain).font(.system(size: 13))
                .focused($focused)
                .onSubmit {
                    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty else { return }
                    add(t)
                    text = ""
                    focused = true
                }
                .onExitCommand { text = ""; focused = false }
                .accessibilityIdentifier(id)
        }
        .padding(.horizontal, 10).frame(height: 32)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}
