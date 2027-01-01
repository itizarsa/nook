import NookKit
import SwiftUI

/// The Scratchpad screen: one live-markdown page, no list, no Save.
struct ScratchpadView: View {
    @Environment(UIState.self) var ui

    var body: some View {
        ScratchpadEditor(draft: ui.scratchpad, fontSize: 15, inset: CGSize(width: 44, height: 28))
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.surface)
    }
}

/// The top bar's Move to Notes: files the pad's text as a note and clears the pad.
struct ScratchpadMoveButton: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        Button {
            if ui.scratchpad.moveToNotes(model) { ui.toast("Moved to Notes") }
        } label: {
            Label("Move to Notes", systemImage: "doc.text").font(.system(size: 12.5, weight: .medium))
        }
        .buttonStyle(.plain).clickable()
        .foregroundStyle(Theme.cobalt)
        .disabled(ui.scratchpad.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .help("File this text as a note and clear the Scratchpad")
        .accessibilityIdentifier("scratchpad.move")
    }
}
