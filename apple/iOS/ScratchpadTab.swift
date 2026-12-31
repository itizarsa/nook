import NookKit
import SwiftUI

/// The Scratchpad tab: one live-markdown page that saves as you type.
struct ScratchpadTab: View {
    @Environment(NookModel.self) var model
    @Environment(Toaster.self) var toaster
    @State var draft = ScratchpadDraft()

    var body: some View {
        VStack(spacing: 0) {
            PhoneHeader(eyebrow: "Saves as you type", title: "Scratchpad") {
                Button {
                    if draft.moveToNotes(model) { toaster.show("Moved to Notes") }
                } label: {
                    Image(systemName: "doc.text").font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.cobalt)
                        .frame(width: 36, height: 36)
                        .background(Theme.surface, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.line, lineWidth: 0.75))
                        .frame(width: 44, height: 44).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Move to Notes")
                .accessibilityIdentifier("scratchpad.move")
            }
            .padding(.horizontal, 16).padding(.top, 8)
            ScratchpadEditor(draft: draft, fontSize: 17, inset: CGSize(width: 16, height: 12))
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 8)
        }
        .background(Theme.canvas)
    }
}
