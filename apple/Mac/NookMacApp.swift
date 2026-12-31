import AppKit
import NookKit
import SwiftUI

@main
enum Entry {
    static func main() {
        if let command = ProcessInfo.processInfo.environment["NOOK_KEYCHAIN_SELFTEST"] { keychainSelfTest(command) }
        NookMacApp.main()
    }

    /// `NOOK_KEYCHAIN_SELFTEST=write:<value>|read|delete` runs one Keychain call on the throwaway
    /// `app.nook.sync.selftest` service, prints the result and quits. It checks that a differently signed build
    /// reads an item without a prompt, and can never touch Nook's real items.
    static func keychainSelfTest(_ command: String) -> Never {
        let store = SecurityCLIStore(service: "app.nook.sync.selftest")
        if command.hasPrefix("write:") {
            store.save("selftest", String(command.dropFirst(6)))
        } else if command == "delete" {
            store.save("selftest", nil)
        }
        print(store.load("selftest") ?? "<none>")
        exit(0)
    }
}

struct NookMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        Window("Nook", id: "main") {
            RootView()
                .environment(delegate.model)
                .environment(delegate.ui)
                .frame(minWidth: 960, minHeight: 600)
                .tint(Theme.cobalt)
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1240, height: 780)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Search or Capture…") { delegate.ui.paletteOpen.toggle() }
                    .keyboardShortcut("k", modifiers: .command)
                Button("Quick Capture Panel") { delegate.showCapturePanel() }
                    .keyboardShortcut(.space, modifiers: [.command, .shift])
            }
            GoCommands(ui: delegate.ui)
            ItemCommands(model: delegate.model, ui: delegate.ui)
        }

        MenuBarExtra {
            MenuBarPanel()
                .environment(delegate.model)
                .environment(delegate.ui)
                .tint(Theme.cobalt)
        } label: {
            Image(systemName: "tray.full")
                .accessibilityLabel("Nook")
        }
        .menuBarExtraStyle(.window)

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
        ui.showCapturePanel = { [weak self] in self?.showCapturePanel() }
        hotKey = HotKey { [weak self] in self?.showCapturePanel() }
        Relaunch.shared.start()
        // Screenshots without input: `-nookScreen matrix`, `-nookPalette YES`, `-nookCapture "text"`, `-nookSelect <title>`, `-nookSidebar hidden`, `-nookTag <tag>`, `-nookNote <title>`,
        // `-nookScratchpad "text"`, `-nookAppearance dark`, `-nookWindowSize 1240x780`. In every build, so screenshots come from the Release app.
        let d = UserDefaults.standard
        if let mode = d.string(forKey: "nookAppearance") { NSApp.appearance = NSAppearance(named: mode == "dark" ? .darkAqua : .aqua) }
        if let size = d.string(forKey: "nookWindowSize")?.split(separator: "x").compactMap({ Double($0) }), size.count == 2 {
            // Re-applied after a window manager has had its say.
            for delay in [0.3, 1.5, 2.5] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    guard let w = NSApp.windows.first(where: { $0.isVisible && !($0 is NSPanel) }), let screen = w.screen ?? NSScreen.main else { return }
                    let f = screen.visibleFrame
                    w.setFrame(NSRect(x: f.midX - size[0] / 2, y: f.midY - size[1] / 2, width: size[0], height: size[1]), display: true)
                }
            }
        }
        if let name = d.string(forKey: "nookScreen"), let screen = UIState.Screen(rawValue: name) { ui.screen = screen }
        if let tag = d.string(forKey: "nookTag") { ui.openTag(tag) }
        if let title = d.string(forKey: "nookNote") { ui.show(model.snapshot.notes.first { $0.title == title }?.id ?? "", model: model) }
        if let text = d.string(forKey: "nookScratchpad") { model.setScratchpad(text.replacingOccurrences(of: "\\n", with: "\n")) }
        if d.bool(forKey: "nookPalette") { ui.paletteOpen = true }
        if d.string(forKey: "nookSidebar") == "hidden" { ui.sidebarShown = false }
        if let title = d.string(forKey: "nookSelect") {
            ui.highlight = model.snapshot.inbox.todo.first { $0.title == title }?.id
        }
        if let text = d.string(forKey: "nookCapture") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.showCapturePanel()
                self?.capturePanel?.prefill(text, destination: CaptureDestination(rawValue: d.string(forKey: "nookDestination") ?? "") ?? .inbox)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // A pending Scratchpad save would otherwise wait out its pause and be lost.
        ui.scratchpad.flush(model)
        Relaunch.shared.willTerminate()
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
    enum Screen: String, CaseIterable {
        case inbox, matrix, notes, library, scratchpad
        /// One tag's items (`tag`), opened from the sidebar's Tags or a tag chip.
        case tag
        var title: String { rawValue.capitalized }
        /// The screens the Go menu and ⌘1–5 switch between.
        static let main: [Screen] = [.inbox, .matrix, .notes, .library, .scratchpad]
    }
    enum Filter: String { case todo, saved }

    var screen: Screen = .inbox { didSet { selection = nil; filter = nil; highlight = nil } }
    var filter: Filter?
    var selection: String?
    /// The note open on the Notes screen. Kept apart from `selection`, which closes on every screen change.
    var noteSelection: String?
    /// A row shown as focused without opening its detail (keyboard focus, debug screenshots).
    var highlight: String?
    var inspectorShown = true
    var sidebarShown = true
    var libraryKind: Kind?
    /// The tag the tag screen shows.
    var tag: String?
    var paletteOpen = false
    /// The Scratchpad's text, kept across screen changes so a pending save survives leaving the page.
    let scratchpad = ScratchpadDraft()
    var toastMessage: String?
    /// The toast's Undo button, when it has one.
    var toastUndo: (() -> Void)?
    /// Set by the app delegate. `NSApp.delegate` is SwiftUI's adaptor, not ours, so views can't reach it.
    @ObservationIgnored var showCapturePanel: () -> Void = {}
    @ObservationIgnored var toastTask: Task<Void, Never>?

    func toast(_ message: String, undo: (() -> Void)? = nil) {
        withAnimation(Motion.snappy) { toastMessage = message; toastUndo = undo }
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(undo == nil ? 2.2 : 5))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.snappy) { self?.toastMessage = nil; self?.toastUndo = nil }
        }
    }

    /// After a delete or Clear: a toast with Undo, and Edit ▸ Undo Delete (⌘Z) on the window's undo stack.
    /// Both restore what `model` deleted last.
    func toastDeleted(_ message: String, model: NookModel) {
        if let undoManager = NSApp.mainWindow?.undoManager ?? NSApp.keyWindow?.undoManager {
            undoManager.registerUndo(withTarget: model) { [weak self] model in
                // AppKit runs undo on the main thread.
                MainActor.assumeIsolated {
                    guard model.canUndoDelete else { return }
                    model.undoDelete()
                    self?.toast("Restored")
                }
            }
            undoManager.setActionName("Delete")
        }
        toast(message) { [weak self] in
            model.undoDelete()
            self?.toast("Restored")
        }
    }

    /// Opens a `nook://item/<id>` mention.
    func open(_ url: URL, model: NookModel) -> OpenURLAction.Result {
        guard url.scheme == "nook", let id = url.pathComponents.last, model.item(id) != nil else {
            openExternally(url)
            return .handled
        }
        show(id, model: model)
        return .handled
    }

    /// Opens an item where it lives: a note from the Notes list on the Notes screen; anything else in the current
    /// screen's detail (the Inbox's side panel from Notes, which has none).
    func show(_ id: String, model: NookModel) {
        if model.snapshot.notes.contains(where: { $0.id == id }) {
            screen = .notes
            noteSelection = id
            return
        }
        if screen == .notes { screen = .inbox }
        highlight = nil
        selection = id
        inspectorShown = true
    }

    /// Shows everything tagged `tag`.
    func openTag(_ tag: String) {
        withAnimation(Motion.snappy) {
            if screen == .tag { selection = nil; highlight = nil } else { screen = .tag }
            self.tag = tag
        }
    }

    /// The item the Item menu and row keys act on: the open detail, else the highlighted row, else the open note.
    func target(_ model: NookModel) -> Item? {
        let id = screen == .notes ? noteSelection ?? model.snapshot.notes.first?.id : selection ?? highlight
        return id.flatMap(model.item).flatMap { $0.deletedAt == nil ? $0 : nil }
    }

    /// Delete from a row's menu, the Item menu or ⌫: soft, with an Undo toast and ⌘Z.
    func delete(_ id: String, model: NookModel) {
        if selection == id { selection = nil }
        if highlight == id { highlight = nil }
        if noteSelection == id { noteSelection = nil }
        model.delete(id)
        toastDeleted("Deleted", model: model)
    }

    func move(_ id: String, to kind: Kind, model: NookModel) {
        model.move(id, to: kind)
        toast(kind == .note ? "Moved to Notes" : "Moved to Library")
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
            AboutSection()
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
