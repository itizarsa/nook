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
                Button("Capture") { delegate.ui.openCapture() }
                    .keyboardShortcut("n", modifiers: .command)
                Button("Search…") { delegate.ui.togglePalette() }
                    .keyboardShortcut("k", modifiers: .command)
                // ⌘⇧Space is the global hotkey for the same panel.
                Button("Quick Capture Panel") { delegate.showCapturePanel() }
                Divider()
                Button("Sync Now") { Task { await delegate.model.syncNow() } }
                    .keyboardShortcut("r", modifiers: .command)
            }
            GoCommands(model: delegate.model, ui: delegate.ui)
            ItemCommands(model: delegate.model, ui: delegate.ui)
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
        ui.showCapturePanel = { [weak self] in self?.showCapturePanel() }
        hotKey = HotKey { [weak self] in self?.showCapturePanel() }
        Relaunch.shared.start()
        // Untitled notes (a blank New note, an agent's capture without a title) get a title from the on-device model.
        Task { [model] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                await AutoTitle.fillUntitled(model)
            }
        }
        // Screenshots without input: `-nookScreen matrix`, `-nookPalette YES`, `-nookCapture "text"` (the panel), `-nookCard "text"` (the card in the window), `-nookSelect <title>`, `-nookSidebar hidden`, `-nookTag <tag>`, `-nookNote <title>`, `-nookOpen <title>`, `-nookToday YES`,
        // `-nookScratchpad "text"`, `-nookFilter todo|saved`, `-nookLibrary link|image|video`, `-nookNotesByTag YES`, `-nookPage <title>`, `-nookAppearance dark`, `-nookWindowSize 1240x780`, `-nookPick "<title>|<title>"`. In every build, so screenshots come from the Release app.
        let d = UserDefaults.standard
        if let mode = d.string(forKey: "nookAppearance") { NSApp.appearance = NSAppearance(named: mode == "dark" ? .darkAqua : .aqua) }
        if let size = d.string(forKey: "nookWindowSize")?.split(separator: "x").compactMap({ Double($0) }), size.count == 2 {
            // No full-screen button, so a tiling window manager leaves the window (and the ones around it) alone.
            for w in NSApp.windows where !(w is NSPanel) { w.collectionBehavior.insert(.fullScreenNone) }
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
        if let name = d.string(forKey: "nookFilter") { ui.filter = UIState.Filter(rawValue: name) }
        if let name = d.string(forKey: "nookLibrary") { ui.libraryKind = Kind(rawValue: name) }
        if d.bool(forKey: "nookNotesByTag") { ui.notesByTag = true }
        if let title = d.string(forKey: "nookPage") {
            let s = model.snapshot
            ui.page = (s.inbox.todo + s.inbox.saved + s.library + s.matrix.values.flatMap { $0 }).first { $0.title == title }?.id
        }
        if let title = d.string(forKey: "nookOpen") {
            let s = model.snapshot
            ui.selection = (s.inbox.todo + s.inbox.saved + s.library + s.matrix.values.flatMap { $0 }).first { $0.title == title }?.id
        }
        if d.bool(forKey: "nookToday") { ui.todayExpanded = true }
        if let title = d.string(forKey: "nookSelect") {
            ui.highlight = model.snapshot.inbox.todo.first { $0.title == title }?.id
        }
        // Inbox rows picked as by ⌘-click, titles split by "|", for screenshots of the selection bar.
        if let titles = d.string(forKey: "nookPick")?.split(separator: "|").map(String.init) {
            let s = model.snapshot
            ui.picked = Set((s.inbox.todo + s.inbox.saved).filter { titles.contains($0.title) }.map(\.id))
        }
        if let text = d.string(forKey: "nookCapture") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.showCapturePanel()
                self?.capturePanel?.prefill(text, destination: CaptureDestination(rawValue: d.string(forKey: "nookDestination") ?? "") ?? .inbox)
            }
        }
        if let text = d.string(forKey: "nookCard") {
            ui.openCapture()
            ui.capture.text = text.replacingOccurrences(of: "\\n", with: "\n")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // A pending Scratchpad save would otherwise wait out its pause and be lost.
        ui.scratchpad.flush(model)
        Relaunch.shared.willTerminate()
    }

    /// ⌘⇧Space from any app, and File ▸ Quick Capture Panel: the launcher over whatever is in front.
    func showCapturePanel() {
        if capturePanel == nil {
            capturePanel = CapturePanel(model: model) { [weak self] message in self?.ui.toast(message) }
        }
        // Over another app you can't see which page Nook is on, so it starts at the Inbox.
        capturePanel?.present(NSApp.isActive ? ui.captureDefault : CaptureDefault())
    }
}

/// View state that isn't data: current screen, filters, selection, palette, toast.
@MainActor @Observable
final class UIState {
    enum Screen: String, CaseIterable {
        case inbox, matrix, notes, library, scratchpad
        /// One tag's items (`tag`), opened from the sidebar's Tags or a tag chip.
        case tag
        /// The Matrix screen is called Tasks; `matrix` stays in code, test identifiers and launch arguments.
        var title: String { self == .matrix ? "Tasks" : rawValue.capitalized }
        /// The screens the Go menu and ⌘1–5 switch between.
        static let main: [Screen] = [.inbox, .scratchpad, .matrix, .notes, .library]
    }
    enum Filter: String { case todo, saved }

    var screen: Screen = .inbox { didSet { selection = nil; page = nil; filter = nil; highlight = nil; picked = [] } }
    var filter: Filter? { didSet { picked = [] } }
    /// Inbox rows picked with ⌘-click or ⇧-click for a bulk action (see Selection.swift).
    var picked: Set<String> = []
    /// Where a ⇧-click range starts: the last row ⌘-clicked.
    var pickAnchor: String?
    /// The item open in the peek sheet over the current list.
    var selection: String?
    /// The item open as a full page in place of the list: a note from Notes, or a peek's expand (⌘↵).
    var page: String?
    /// A row shown as focused without opening its detail (keyboard focus, debug screenshots).
    var highlight: String?
    var sidebarShown = true
    /// Notes grouped by tag rather than by when they were edited.
    var notesByTag = false
    /// The Inbox's Today card open into the day's timeline.
    var todayExpanded = false
    /// The capture card in the window, open while `capture.shown`.
    let capture = CaptureState()
    var libraryKind: Kind?
    /// The link whose URL field is open, from the peek's Edit URL button.
    var editingURL: String?
    /// A note to open for editing with this text: the task strip's Checklist button adds an empty item.
    var noteDraft: (id: String, text: String)?
    /// Bumped by Space on an open image or video, which shows it in Quick Look.
    var quickLook = 0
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
    /// Reopens the main window after it was closed; set from the window's `openWindow` while it is up.
    @ObservationIgnored var openMainWindow: () -> Void = {}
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
        toastUndoable(message, action: "Delete", restored: "Restored", model: model,
                      canUndo: { $0.canUndoDelete }, undo: { $0.undoDelete() })
    }

    /// After a batch move out of the Inbox: the same toast and ⌘Z, putting every item back.
    func toastFiled(_ message: String, model: NookModel) {
        toastUndoable(message, action: "Move Out of Inbox", restored: "Back in Inbox", model: model,
                      canUndo: { $0.canUndoFile }, undo: { $0.undoFile() })
    }

    func toastUndoable(_ message: String, action: String, restored: String, model: NookModel,
                       canUndo: @escaping (NookModel) -> Bool, undo: @escaping (NookModel) -> Void) {
        if let undoManager = NSApp.mainWindow?.undoManager ?? NSApp.keyWindow?.undoManager {
            undoManager.registerUndo(withTarget: model) { [weak self] model in
                // AppKit runs undo on the main thread.
                MainActor.assumeIsolated {
                    guard canUndo(model) else { return }
                    undo(model)
                    self?.toast(restored)
                }
            }
            undoManager.setActionName(action)
        }
        toast(message) { [weak self] in
            guard canUndo(model) else { return }
            undo(model)
            self?.toast(restored)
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

    /// Opens an item where it lives: a note as a full page on Notes; anything else in a peek sheet over the current
    /// list (over the Inbox from screens without one).
    func show(_ id: String, model: NookModel) {
        if model.snapshot.notes.contains(where: { $0.id == id }) {
            screen = .notes
            page = id
            return
        }
        // Anything else peeks over where you are, a note's page included, rather than jumping to the Inbox.
        highlight = nil
        selection = id
    }

    /// The peek's expand button (⌘↵): the item as a full page.
    func expand() {
        guard let id = selection else { return }
        withAnimation(Motion.snappy) { page = id; selection = nil; highlight = id }
    }

    /// Back from a full page (⌘[) to the list it came from.
    func back() {
        withAnimation(Motion.snappy) { page = nil }
    }

    /// ⌘N: the capture card over whatever is open. On an open card ⌘N is the Note chip's key.
    func openCapture() {
        guard !capture.shown else { capture.destination = .note; return }
        paletteOpen = false
        capture.prepare(captureDefault)
        capture.shown = true
    }

    func closeCapture() { capture.shown = false }

    /// ⌘K, in place of the capture card, which keeps its draft.
    func togglePalette() {
        closeCapture()
        paletteOpen.toggle()
    }

    /// The palette or the capture card is up, so keys for the page under it do nothing.
    var keysTaken: Bool { paletteOpen || capture.shown }

    /// Where the page's captures go: a task in Do from Tasks, a note from Notes, the Inbox with its tag from a tag.
    var captureDefault: CaptureDefault {
        switch screen {
        case .matrix: CaptureDefault(destination: .do)
        case .notes: CaptureDefault(destination: .note)
        case .tag: CaptureDefault(tags: tag.map { [$0] } ?? [])
        case .inbox, .library, .scratchpad: CaptureDefault()
        }
    }

    /// Shows everything tagged `tag`.
    func openTag(_ tag: String) {
        withAnimation(Motion.snappy) {
            if screen == .tag { selection = nil; highlight = nil } else { screen = .tag }
            self.tag = tag
        }
    }

    /// The item the Item menu and row keys act on: the open page, else the peek, else the highlighted row.
    func target(_ model: NookModel) -> Item? {
        let id = page ?? selection ?? highlight
        return id.flatMap(model.item).flatMap { $0.deletedAt == nil ? $0 : nil }
    }

    /// What the peek shows once the items in `ids` leave the list: the next item, else the one before, else nothing.
    /// So a pass through the Inbox needs no reopening.
    func peekAfter(_ ids: [String], model: NookModel) -> String? {
        let list = listIDs(model)
        guard page == nil, let id = selection, let i = list.firstIndex(of: id) else { return nil }
        return list[i...].first { !ids.contains($0) } ?? list[..<i].last { !ids.contains($0) }
    }

    /// The task open in the peek or on a page, whose quadrant ⌘1–4 set.
    func openTask(_ model: NookModel) -> Item? {
        guard !keysTaken else { return nil }
        return (page ?? selection).flatMap(model.item).flatMap { $0.kind == .task && $0.deletedAt == nil ? $0 : nil }
    }

    /// Delete from a row's menu, the Item menu or ⌫: soft, with an Undo toast and ⌘Z. An open peek moves on.
    func delete(_ id: String, model: NookModel) {
        if selection == id {
            selection = peekAfter([id], model: model)
            highlight = selection
        }
        if highlight == id { highlight = nil }
        if page == id { page = nil }
        model.delete(id)
        toastDeleted("Deleted", model: model)
    }

    /// Puts a task on today's next free half hour, if one is left.
    func scheduleToday(_ id: String, model: NookModel) {
        guard let at = model.freeSlot(on: Clock.now, now: Clock.now, for: id) else { return toast("No free half hour left today") }
        model.schedule(id, at: at)
        toast("Scheduled")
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
