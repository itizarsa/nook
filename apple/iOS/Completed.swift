import NookKit
import SwiftUI

/// Done tasks, out of the open lists: collapsed by default, the header shows the count, Clear deletes them all.
/// The Inbox passes its done tasks (`inboxOnly`); the Matrix passes every done task, one section for all quadrants.
struct CompletedSection: View {
    @Environment(NookModel.self) var model
    @Environment(Toaster.self) var toaster
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    let tasks: [Item]
    var inboxOnly = false
    @State var expanded = false

    var body: some View {
        if !tasks.isEmpty {
            Section {
                if expanded {
                    ForEach(tasks) { PhoneTaskRow(item: $0) }
                }
            } header: {
                HStack(spacing: 6) {
                    Button { withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { expanded.toggle() } } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.ink3)
                                .rotationEffect(.degrees(expanded ? 90 : 0))
                            GroupLabel(title: "Completed", count: tasks.count, id: "completed")
                        }
                        .frame(minHeight: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(expanded ? "Hide completed" : "Show completed")
                    .accessibilityIdentifier("completed.toggle")
                    Spacer()
                    // No confirmation: the toast's Undo brings them back.
                    Button("Clear") {
                        let n = model.clearCompleted(inboxOnly: inboxOnly)
                        toaster.showDeleted("Cleared \(counted(n, "task"))", model: model)
                    }
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.cobalt).textCase(nil)
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("completed.clear")
                }
            }
        }
    }
}
