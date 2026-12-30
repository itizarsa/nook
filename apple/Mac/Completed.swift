import NookKit
import SwiftUI

/// Done tasks, out of the open lists: collapsed by default, the rule shows the count, Clear deletes them all.
/// The Inbox passes its done tasks (`inboxOnly`); the Matrix passes every done task, one section for all quadrants.
struct CompletedSection: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    let tasks: [Item]
    var inboxOnly = false
    /// Caps the expanded list so it scrolls instead of pushing the Matrix plane away.
    var maxHeight: CGFloat?
    @State var expanded = false
    @State var confirmClear = false

    var body: some View {
        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Button { withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { expanded.toggle() } } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.right").font(.system(size: 9.5, weight: .bold)).foregroundStyle(Theme.ink3)
                                .rotationEffect(.degrees(expanded ? 90 : 0))
                            SectionRule(title: "Completed", count: tasks.count, id: "completed")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(expanded ? "Hide completed tasks" : "Show completed tasks")
                    .accessibilityLabel(expanded ? "Hide completed" : "Show completed")
                    .accessibilityIdentifier("completed.toggle")
                    Button("Clear") { confirmClear = true }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.cobalt)
                        .help("Delete all completed tasks")
                        .accessibilityIdentifier("completed.clear")
                }
                if expanded {
                    let rows = VStack(spacing: 2) { ForEach(tasks) { TaskRow(item: $0) } }
                    if let maxHeight {
                        ViewThatFits(in: .vertical) { rows; ScrollView { rows } }.frame(maxHeight: maxHeight)
                    } else {
                        rows
                    }
                }
            }
            .confirmationDialog("Delete \(counted(tasks.count, "completed task"))?", isPresented: $confirmClear) {
                Button("Delete", role: .destructive) {
                    if let id = ui.selection, tasks.contains(where: { $0.id == id }) { ui.selection = nil }
                    let n = model.clearCompleted(inboxOnly: inboxOnly)
                    ui.toast("Cleared \(counted(n, "task"))")
                }
                .accessibilityIdentifier("completed.clear.confirm")
            } message: {
                Text("They're deleted on every device.")
            }
        }
    }
}
