import AppKit
import NookKit
import SwiftUI

/// Keys on a screen's rows: ↑↓ move the highlight (an open detail follows it), Space ticks a task or shows an open image
/// full size, E moves out of the Inbox, ⌫ deletes as the row menu does, ↵ opens. `ids` are the rows in screen order. Keys typed into a text field stay with the field.
struct RowKeys: ViewModifier {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let ids: [String]
    /// The row the keys start from; the highlight, else the open detail.
    var current: String?
    let highlight: (String) -> Void
    let open: (String) -> Void
    @FocusState var focused: Bool

    func body(content: Content) -> some View {
        content
            // Keys only: a click mustn't take focus, or it fights row drags and the palette's field.
            .focusable(interactions: .edit)
            .focusEffectDisabled()
            .focused($focused)
            .onAppear { claim() }
            .onChange(of: ui.keysTaken) { if ui.keysTaken { focused = false } else { claim() } }
            .onChange(of: current) { if current != nil, !editingText { claim() } }
            .onKeyPress(.downArrow) { step(1) }
            .onKeyPress(.upArrow) { step(-1) }
            .onKeyPress(.return) {
                act { item in
                    open(item.id)
                    // The opened detail's title field would take the keys (⌫ would edit it); keep them here.
                    DispatchQueue.main.async { claim() }
                }
            }
            .onKeyPress(.space) {
                act { item in
                    if item.isMedia, ui.selection == item.id { ui.quickLook += 1 }
                    guard item.kind == .task else { return }
                    withAnimation(Motion.snappy) { model.toggleDone(item) }
                }
            }
            .onKeyPress(keys: ["e"], phases: .down) { $0.modifiers.isEmpty ? moveOut() : .ignored }
            // ⌫ reaches a view as the delete command, not as a key press.
            .onDeleteCommand { _ = remove() }
            .onPasteCommand(of: MediaDrop.types) { providers in
                MediaDrop.capture(providers, to: .inbox, model: model) { ui.toast($0) }
            }
    }

    /// Takes the keys unless the palette or the capture card has them.
    func claim() { if !ui.keysTaken { focused = true } }

    /// A text field or editor has the keys.
    var editingText: Bool { NSApp.keyWindow?.firstResponder is NSText }

    func step(_ by: Int) -> KeyPress.Result {
        guard !editingText, !ids.isEmpty else { return .ignored }
        let i = current.flatMap(ids.firstIndex(of:)).map { min(max($0 + by, 0), ids.count - 1) } ?? (by > 0 ? 0 : ids.count - 1)
        withAnimation(Motion.snappy) { highlight(ids[i]) }
        return .handled
    }

    func act(_ run: (Item) -> Void) -> KeyPress.Result {
        guard !editingText, let id = current, let item = model.item(id) else { return .ignored }
        run(item)
        return .handled
    }

    /// E: the picked rows, else this one, out of the Inbox; the highlight takes the next row.
    func moveOut() -> KeyPress.Result {
        guard !editingText else { return .ignored }
        if !ui.picked.isEmpty {
            ui.moveOut(ui.pickedIDs(model).filter { model.item($0)?.canMoveOut == true }, model: model)
            return .handled
        }
        guard let id = current, model.item(id)?.canMoveOut == true else { return .ignored }
        let next = neighbour(id)
        ui.moveOut([id], model: model)
        if ui.screen == .inbox, let next { withAnimation(Motion.snappy) { highlight(next) } }
        return .handled
    }

    /// The next row, else the one before.
    func neighbour(_ id: String) -> String? {
        ids.firstIndex(of: id).flatMap { i in ids.indices.contains(i + 1) ? ids[i + 1] : (i > 0 ? ids[i - 1] : nil) }
    }

    func remove() -> KeyPress.Result {
        guard !editingText else { return .ignored }
        if !ui.picked.isEmpty {
            ui.delete(ui.pickedIDs(model), model: model)
            return .handled
        }
        guard let id = current else { return .ignored }
        // Keep a highlight in the list.
        let next = neighbour(id)
        withAnimation(Motion.snappy) {
            ui.delete(id, model: model)
            if let next { highlight(next) }
        }
        return .handled
    }
}

extension View {
    /// Row keys for a list whose rows open in a side panel: the highlight is `ui.highlight`, ↵ opens the detail.
    func rowKeys(_ ids: [String], ui: UIState) -> some View {
        modifier(RowKeys(ids: ids, current: ui.highlight ?? ui.selection,
                         highlight: { id in
                             ui.highlight = id
                             // An open detail follows the highlight.
                             if ui.selection != nil { ui.selection = id }
                         },
                         open: { id in
                             ui.highlight = id
                             ui.selection = id
                         }))
    }
}

/// The Go menu: ⌘1–5 switch screens, ⌘[ goes back from a full page.
struct GoCommands: Commands {
    let model: NookModel
    let ui: UIState

    var body: some Commands {
        CommandMenu("Go") { GoCommandsMenu(model: model, ui: ui) }
    }
}

/// A view so the shortcuts follow what is open: ⌘1–4 belong to the capture card's chips, else to an
/// open task's quadrants (Item ▸ Move to).
struct GoCommandsMenu: View {
    let model: NookModel
    let ui: UIState

    var body: some View {
        let taken = ui.capture.shown || ui.openTask(model) != nil
        ForEach(Array(UIState.Screen.main.enumerated()), id: \.element) { i, screen in
            Button(screen.title) { withAnimation(Motion.snappy) { ui.screen = screen } }
                .keyboardShortcut(taken && i < Quadrant.allCases.count ? nil : .digit(i + 1))
        }
        Divider()
        Button("Back") { ui.back() }
            .keyboardShortcut("[", modifiers: .command)
    }
}

extension KeyboardShortcut {
    static func digit(_ n: Int) -> KeyboardShortcut { KeyboardShortcut(KeyEquivalent(Character("\(n)")), modifiers: .command) }
}

/// The Item menu: the row menu's actions on the open or highlighted item (`UIState.target`).
struct ItemCommands: Commands {
    let model: NookModel
    let ui: UIState

    var body: some Commands {
        CommandMenu("Item") { ItemCommandsMenu(model: model, ui: ui) }
    }
}

/// A view so the menu follows the selection through observation.
struct ItemCommandsMenu: View {
    let model: NookModel
    let ui: UIState

    var body: some View {
        let item = ui.target(model)
        let task = item?.kind == .task ? item : nil
        let link = item?.kind == .link ? item?.url.flatMap(URL.init(string:)) : nil
        Button("Open in Browser") { if let link { openExternally(link) } }
            .keyboardShortcut("o", modifiers: .command)
            .disabled(link == nil)
        Divider()
        Button(task?.isDone == true ? "Mark as Not Done" : "Mark as Done") { if let task { model.toggleDone(task) } }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(task == nil)
        Menu("Move to") {
            let open = ui.openTask(model) != nil
            ForEach(Array(Quadrant.allCases.enumerated()), id: \.element) { i, q in
                Button(q.name) { if let task { withAnimation(Motion.land) { model.setQuadrant(task.id, q) } } }
                    .keyboardShortcut(open ? .digit(i + 1) : nil)
                    .disabled(task?.quadrant == q)
            }
        }
        .disabled(task == nil)
        Menu("Schedule") {
            Button("Today, Next Free Half Hour") {
                guard let task else { return }
                ui.scheduleToday(task.id, model: model)
            }
            Button("Tomorrow at 09:00") {
                guard let task else { return }
                let cal = model.calendar
                model.schedule(task.id, at: cal.date(byAdding: .day, value: 1, to: Date()).flatMap { cal.date(bySettingHour: 9, minute: 0, second: 0, of: $0) })
                ui.toast("Scheduled")
            }
            Divider()
            Button("Clear Schedule") { if let task { model.schedule(task.id, at: nil) } }
                .disabled(task.map { model.snapshot.scheduled[$0.id] == nil } ?? true)
        }
        .disabled(task == nil)
        Divider()
        // No ⌘⌫: in a text field it deletes to the line start, and the menu would take it first. ⌫ on a row deletes.
        Button("Delete") { if let item { ui.delete(item.id, model: model) } }
            .disabled(item == nil)
    }
}
