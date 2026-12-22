import NookKit
import SwiftUI

@main
struct NookiOSApp: App {
    #if DEBUG
    @State var model = NookModel.launch(seedIfEmpty: true)
    #else
    @State var model = NookModel.launch(seedIfEmpty: false)
    #endif
    @State var toast: String?

    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Inbox", systemImage: "tray") { InboxScreen(toast: $toast) }
                    .badge(model.snapshot.inbox.needsYou.count)
                Tab("Today", systemImage: "calendar") { TodayTab() }
                Tab("Matrix", systemImage: "square.grid.2x2") { MatrixTab() }
                Tab("Library", systemImage: "books.vertical") { LibraryTab() }
            }
            .tint(Theme.planBase)
            .environment(model)
            .environment(\.openURL, OpenURLAction { url in url.scheme == "nook" ? .handled : .systemAction })
            .overlay(alignment: .top) {
                if let toast {
                    Label(toast, systemImage: "checkmark")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.white)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Theme.ink, in: Capsule())
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .task {
                            try? await Task.sleep(for: .seconds(2.2))
                            withAnimation { self.toast = nil }
                        }
                        .accessibilityIdentifier("toast")
                }
            }
        }
    }
}
