import AppKit
import NookKit
import SwiftUI

/// The menu bar item's window: a capture field with the destination pills, today's blocks and the sync status.
struct MenuBarPanel: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.openWindow) var openWindow
    @State var text = ""
    @State var destination = CaptureDestination.inbox
    @State var captured: String?
    @FocusState var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 22, height: 22).background(Theme.cobalt, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                TextField("Capture anything", text: $text)
                    .textFieldStyle(.plain).font(.system(size: 14))
                    .focused($focused)
                    .onSubmit(capture)
                    .accessibilityIdentifier("menubar.input")
            }
            .padding(.horizontal, 10).frame(height: 38)
            .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            DestinationPills(selection: $destination, idPrefix: "menubar")
                .controlSize(.small)
            if let captured {
                Label(captured, systemImage: "checkmark").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.live)
                    .accessibilityIdentifier("menubar.captured")
            }

            Rectangle().fill(Theme.line).frame(height: 1)
            HStack {
                Text("TODAY").font(.mono(11, .medium)).tracking(0.8).foregroundStyle(Theme.ink3)
                Spacer()
                Text(Clock.now.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))).font(.mono(11)).foregroundStyle(Theme.ink3)
            }
            let blocks = todayBlocks
            if blocks.isEmpty {
                Text("Nothing planned").font(.system(size: 12.5)).foregroundStyle(Theme.ink3)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(blocks, id: \.self) { b in
                        HStack(spacing: 8) {
                            Text("\(hourText(b.startMin))–\(hourText(b.endMin))").font(.mono(11.5)).foregroundStyle(Theme.ink3)
                                .frame(width: 92, alignment: .leading)
                            Text(b.title).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .accessibilityIdentifier("menubar.blocks")
            }

            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 7) {
                Circle().fill(statusLive ? Theme.live : Theme.ink3).frame(width: 6.5, height: 6.5)
                Text(statusText).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.ink2).lineLimit(1)
                    .accessibilityIdentifier("menubar.sync")
                Spacer()
                Button("Scratchpad") {
                    ui.screen = .scratchpad
                    openWindow(id: "main")
                    NSApp.activate()
                }
                .buttonStyle(.plain).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.cobalt)
                .accessibilityIdentifier("menubar.scratchpad")
                Button("Open Nook") {
                    openWindow(id: "main")
                    NSApp.activate()
                }
                .buttonStyle(.plain).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.cobalt)
                .accessibilityIdentifier("menubar.open")
            }
        }
        .padding(14)
        .frame(width: 340)
        .onAppear { focused = true; captured = nil }
    }

    func capture() {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        model.capture(t, to: destination)
        captured = destination.toast
        text = ""
        destination = .inbox
    }

    /// Today's plan, whatever day the Inbox's week strip shows.
    var todayBlocks: [Block] {
        let today = dayString(Clock.now, calendar: model.calendar)
        if dayString(model.selectedDate, calendar: model.calendar) == today { return model.snapshot.blocks }
        _ = model.snapshot // refresh with every write
        return (try? model.db.writer.read { try Queries.blocks($0, date: today) }) ?? []
    }

    var statusLive: Bool {
        switch model.syncStatus {
        case .idle, .syncing: true
        default: false
        }
    }

    var statusText: String {
        let host = URL(string: model.serverURL)?.host() ?? model.serverURL
        switch model.syncStatus {
        case .off: return model.connected ? "Sync paused" : "Not signed in · local only"
        case .idle: return "Synced with \(host)"
        case .syncing: return "Syncing…"
        case .offline: return "Offline · changes wait to sync"
        case .signedOut: return "Signed out"
        case .failed(let message): return "Sync failed: \(message)"
        }
    }
}
