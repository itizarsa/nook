import AppKit
import NookKit
import SwiftUI

@main
struct NookMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        Window("Nook", id: "main") {
            RootView()
                .environment(delegate.model)
                .environment(delegate.ui)
                .frame(minWidth: 920, minHeight: 600)
        }
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(width: 1360, height: 860)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Search or Capture…") { delegate.ui.paletteOpen.toggle() }
                    .keyboardShortcut("k", modifiers: .command)
                Button("Quick Capture Panel") { delegate.showCapturePanel() }
                    .keyboardShortcut(.space, modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView().environment(delegate.model)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    #if DEBUG
    let model = NookModel.launch(seedIfEmpty: true)
    #else
    let model = NookModel.launch(seedIfEmpty: false)
    #endif
    let ui = UIState()
    var hotKey: HotKey?
    var capturePanel: CapturePanel?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // `nook://` URLs: the OAuth redirect from the browser, or an item link.
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(getURL(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    @objc func getURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue, let url = URL(string: s) else { return }
        if BrowserSignIn.shared.handle(url) { return }
        _ = ui.open(url, model: model)
        NSApp.activate()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKey = HotKey { [weak self] in self?.showCapturePanel() }
    }

    func showCapturePanel() {
        if capturePanel == nil {
            capturePanel = CapturePanel(model: model) { [weak self] message in self?.ui.toast(message) }
        }
        capturePanel?.present()
    }
}

/// View state that isn't data: current screen, filters, selection, palette, toast.
@MainActor @Observable
final class UIState {
    enum Screen: String, CaseIterable { case inbox, today, matrix, notes, library }
    enum Filter: String { case todo, saved }

    var screen: Screen = .inbox { didSet { selection = nil; filter = nil } }
    var filter: Filter?
    var selection: String?
    var libraryKind: Kind?
    var paletteOpen = false
    var toastMessage: String?
    @ObservationIgnored var toastTask: Task<Void, Never>?

    func toast(_ message: String) {
        withAnimation(.easeOut(duration: 0.2)) { toastMessage = message }
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { self?.toastMessage = nil }
        }
    }

    /// Opens a `nook://item/<id>` mention.
    func open(_ url: URL, model: NookModel) -> OpenURLAction.Result {
        guard url.scheme == "nook", let id = url.pathComponents.last, model.item(id) != nil else { return .systemAction }
        screen = .inbox
        selection = id
        return .handled
    }
}

struct SettingsView: View {
    @Environment(NookModel.self) var model
    @State var url = ""
    @State var clientId = ""
    @State var clientSecret = ""

    var body: some View {
        Form {
            AccountSection()
            Section {
                TextField("Server URL", text: $url, prompt: Text(SyncSettings.defaultServer.absoluteString))
                TextField("Access client ID", text: $clientId)
                SecureField("Access client secret", text: $clientSecret)
                HStack {
                    Spacer()
                    Button("Save") {
                        model.serverURL = url
                        model.accessClientId = clientId
                        model.accessClientSecret = clientSecret
                        url = model.serverURL
                    }
                }
            } header: {
                Text("Advanced")
            } footer: {
                Text("A service token is for headless or debug use. Signing in with Google takes priority.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            url = model.serverURL
            clientId = model.accessClientId
            clientSecret = model.accessClientSecret
        }
    }
}
