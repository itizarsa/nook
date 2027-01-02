import AppKit
import NookKit
import SwiftUI

/// Multi-select on the Inbox: ⌘-click toggles a row, ⇧-click adds the range from the last ⌘-clicked row, esc clears.
/// A plain click still opens the peek. Bulk actions each get one Undo.
extension UIState {
    /// Whether a click with these modifiers picks rather than opens.
    func picks(_ flags: NSEvent.ModifierFlags) -> Bool {
        screen == .inbox && page == nil && (flags.contains(.command) || flags.contains(.shift))
    }

    func pick(_ id: String, range: Bool, in ids: [String]) {
        // Start from the row already open or highlighted, as Finder does.
        if picked.isEmpty, let current = selection ?? highlight, current != id, ids.contains(current) {
            picked = [current]
            pickAnchor = current
        }
        if range, let anchor = pickAnchor, let a = ids.firstIndex(of: anchor), let b = ids.firstIndex(of: id) {
            picked.formUnion(ids[min(a, b)...max(a, b)])
        } else {
            if picked.contains(id) { picked.remove(id) } else { picked.insert(id) }
            pickAnchor = id
        }
        selection = nil
        highlight = id
    }

    func clearPicked() {
        picked = []
        pickAnchor = nil
    }

    /// The picked rows still on screen, in list order.
    func pickedIDs(_ model: NookModel) -> [String] { listIDs(model).filter(picked.contains) }

    /// Files items out of the Inbox with one Undo.
    func moveOut(_ ids: [String], model: NookModel) {
        // On the Inbox the item leaves the list, so an open peek moves on. Other screens keep showing it.
        let next = screen == .inbox ? peekAfter(ids, model: model) : selection
        let advances = selection.map(ids.contains) ?? false
        let n = withAnimation(Motion.snappy) {
            let n = model.file(ids)
            if n > 0, advances { selection = next; highlight = next ?? highlight }
            return n
        }
        clearPicked()
        guard n > 0 else { return }
        toastFiled(ids.count == 1 ? "Moved out of Inbox" : "Moved \(counted(n, "item")) out of Inbox", model: model)
    }

    /// Every saved item out of the Inbox: the Saved header's button and the ⌘K command.
    func moveAllSavedOut(model: NookModel) {
        moveOut(model.snapshot.inbox.saved.map(\.id), model: model)
    }

    /// Deletes items with one Undo.
    func delete(_ ids: [String], model: NookModel) {
        guard !ids.isEmpty else { return }
        if let s = selection, ids.contains(s) { selection = nil }
        if let h = highlight, ids.contains(h) { highlight = nil }
        withAnimation(Motion.snappy) { model.delete(ids) }
        clearPicked()
        toastDeleted("Deleted \(counted(ids.count, "item"))", model: model)
    }
}

/// The right-click menu on a row that is part of a multi-selection: acts on all of it.
@MainActor func pickedMenuSections(_ ids: [String], model: NookModel, ui: UIState) -> [[MenuEntry]] {
    let inInbox = ids.filter { model.item($0)?.inboxAt != nil }
    var sections: [[MenuEntry]] = []
    if !inInbox.isEmpty {
        sections.append([MenuEntry(title: "Move \(counted(inInbox.count, "Item")) out of Inbox", icon: "archivebox") {
            ui.moveOut(inInbox, model: model)
        }])
    }
    sections.append([MenuEntry(title: "Clear Selection", icon: "xmark", shortcut: "esc") { withAnimation(Motion.snappy) { ui.clearPicked() } }])
    sections.append([MenuEntry(title: "Delete \(counted(ids.count, "Item"))", icon: "trash", shortcut: "⌫", destructive: true) {
        ui.delete(ids, model: model)
    }])
    return sections
}

/// In place of the capture bar while 2+ Inbox rows are picked: the count, then Move out, Delete and Clear in the
/// peek bar's buttons.
struct SelectionBar: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        let ids = ui.pickedIDs(model)
        let inInbox = ids.filter { model.item($0)?.inboxAt != nil }
        HStack(spacing: 4) {
            Text("\(ids.count)").font(.mono(12.5, .semibold)).foregroundStyle(Theme.cobalt)
                .contentTransition(.numericText())
                .padding(.leading, 8)
            Text("selected").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink2)
            Spacer(minLength: 16)
            IconButton(icon: "archivebox", help: "Move out of Inbox", id: "selection.moveOut") { ui.moveOut(inInbox, model: model) }
                .disabled(inInbox.isEmpty)
            IconButton(icon: "trash", help: "Delete", id: "selection.delete") { ui.delete(ids, model: model) }
            Rectangle().fill(Theme.line).frame(width: 1, height: 16).padding(.horizontal, 6)
            IconButton(icon: "xmark", help: "Clear selection (esc)", id: "selection.clear", tipAlignment: .topTrailing) {
                withAnimation(Motion.snappy) { ui.clearPicked() }
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 46)
        .frame(maxWidth: 420)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.strongLine, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
        .shadow(color: .black.opacity(0.3), radius: 20, y: 14)
        .padding(.horizontal, 32).padding(.bottom, 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("selection-bar")
    }
}
