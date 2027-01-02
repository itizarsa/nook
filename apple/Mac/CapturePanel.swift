import AppKit
import Carbon.HIToolbox
import NookKit
import SwiftUI

/// Global ⌘⇧Space through Carbon's RegisterEventHotKey (no Accessibility permission needed).
final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    let action: @MainActor @Sendable () -> Void

    init(keyCode: Int = kVK_Space, modifiers: Int = cmdKey | shiftKey, action: @escaping @MainActor @Sendable () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, user in
            guard let user else { return OSStatus(noErr) }
            let action = Unmanaged<HotKey>.fromOpaque(user).takeUnretainedValue().action
            DispatchQueue.main.async { action() }
            return OSStatus(noErr)
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: 0x4E4F_4F4B, id: 1),
                            GetApplicationEventTarget(), 0, &ref)
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}

extension CaptureDestination {
    var key: String {
        switch self {
        case .inbox: "⌘0"
        case .do: "⌘1"
        case .plan: "⌘2"
        case .today: "⌘T"
        case .note: "⌘N"
        }
    }

    /// The same key as a shortcut.
    var shortcut: KeyEquivalent { KeyEquivalent(Character(key.suffix(1).lowercased())) }

    /// What saving here does, on the card's button and in ⌘K.
    var action: String { taskQuadrant != nil ? "Add task" : self == .note ? "Create note" : "Capture" }

    var color: Color { quadrant.map(Theme.q) ?? Theme.cobalt }
    var tint: Color { quadrant.map(Theme.qTint) ?? Theme.cobaltTint }
}

/// Where a page's captures go unless you pick another chip, and the tags they carry.
struct CaptureDefault: Equatable {
    var destination = CaptureDestination.inbox
    var tags: [String] = []
}

/// What the capture card holds. The card in the window and the ⌘⇧Space panel each keep one, so what you typed stays as a
/// draft until you save it or quit.
@MainActor @Observable
final class CaptureState {
    var text = ""
    var destination = CaptureDestination.inbox
    var tags: [String] = []
    var shown = false
    /// The clipboard's web URL, which ↵ on an empty field saves as a link.
    var clipboardURL: String?
    /// The clipboard holds an image or a file, which ↵ on an empty field saves.
    var clipboardMedia = false
    var dropTargeted = false
    /// The file picker is open, so the panel stays though it isn't the key window.
    var attaching = false

    /// Readies the card. A draft keeps the destination it was typed for; an empty card starts at `start`.
    func prepare(_ start: CaptureDefault) {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            text = ""
            destination = start.destination
            tags = start.tags
        }
        let clip = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        clipboardURL = (clip.hasPrefix("http://") || clip.hasPrefix("https://")) && !clip.contains(where: \.isWhitespace) ? clip : nil
        clipboardMedia = clipboardURL == nil && !MediaDrop.pasteboardProviders().isEmpty
    }
}

/// The ⌘⇧Space launcher: the capture card over any app. A titled NSPanel can become key, so the field takes typing; as a nonactivating
/// panel it does so without activating Nook, so the main window stays put (and a window manager stays on its
/// workspace) and the app underneath keeps focus when it closes.
@MainActor
final class CapturePanel {
    /// Room for the card at its tallest; the rest of the panel is clear.
    static let height: CGFloat = 360
    let panel: NSPanel
    let state = CaptureState()
    var monitor: Any?
    var observer: NSObjectProtocol?

    init(model: NookModel, onCapture: @escaping (String) -> Void) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 680, height: Self.height),
                        styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
                        backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { panel.standardWindowButton(b)?.isHidden = true }
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false // SwiftUI draws the card's shadow
        let state = state
        panel.contentView = NSHostingView(rootView: CapturePanelCard(model: model, state: state, onDone: { [weak self] message in
            self?.dismiss()
            if let message { onCapture(message) }
        }, toast: onCapture))
    }

    func present(_ start: CaptureDefault) {
        state.prepare(start)
        // Centred in the upper third of the screen under the pointer.
        let mouse = NSEvent.mouseLocation
        if let screen = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.maxY - screen.height / 3 + 80 - size.height))
        }
        panel.makeKeyAndOrderFront(nil)
        // A click anywhere else closes it: in another app (global monitor), or in Nook (the panel resigns key).
        if monitor == nil {
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { if self?.state.attaching == false { self?.dismiss() } }
            }
        }
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self, self.state.shown, !self.state.attaching { self.dismiss() } }
            }
        }
        withAnimation(Motion.pick(Motion.land, reduce: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) { state.shown = true }
    }

    func dismiss() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        withAnimation(Motion.snappy) { state.shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, !self.state.shown else { return }
            self.panel.orderOut(nil)
        }
    }

    func prefill(_ text: String, destination: CaptureDestination) {
        state.text = text
        state.destination = destination
    }
}

/// The capture card: several lines of text, a chip per destination, attach, and a button naming what ↵ does. The window
/// shows it over any page (⌘N), and the ⌘⇧Space panel over other apps. The first line is the title and the rest the note;
/// `#tag` words become tags, a URL a link, and `!do` makes a task in Do.
struct CaptureField: View {
    let model: NookModel
    @Bindable var state: CaptureState
    /// The identifiers' prefix: `capture` in the window, `capture-panel` in the panel.
    let id: String
    /// Closes the card, with the toast for what it saved.
    let onDone: (String?) -> Void
    /// A toast that may come after the card closes (media loads off the main thread).
    let toast: (String) -> Void
    @FocusState var focused: Bool
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                TextField(prompt, text: $state.text, axis: .vertical)
                    .textFieldStyle(.plain).font(.system(size: 17)).lineLimit(1...8)
                    .foregroundStyle(Theme.ink)
                    .focused($focused)
                    .onSubmit { done() }
                    // ⌥↵ adds a line in any text field; so does ⇧↵ here.
                    .onKeyPress(keys: [.return], phases: .down) { press in
                        guard press.modifiers == .shift, let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return .ignored }
                        editor.insertNewlineIgnoringFieldEditor(nil)
                        return .handled
                    }
                    .onExitCommand { onDone(nil) }
                    .accessibilityIdentifier("\(id).input")
                if !state.tags.isEmpty {
                    HStack(spacing: 6) { ForEach(state.tags, id: \.self) { tag($0) } }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 18)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 3) {
                ForEach(CaptureDestination.allCases, id: \.self) { chip($0) }
                Spacer(minLength: 8)
                IconButton(icon: "paperclip", help: "Add images or videos", id: "\(id).attach") { attach() }
                saveButton
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(Theme.inspector)
        }
        .frame(width: 640)
        .background(Theme.raised)
        .mediaDrop($state.dropTargeted, cornerRadius: 16) { save($0) }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.cobalt.opacity(0.6), lineWidth: 1))
        .shadow(color: .black.opacity(0.2), radius: 2, y: 2)
        .shadow(color: .black.opacity(0.4), radius: 24, y: 16)
        .animation(Motion.pick(Motion.snappy, reduce: reduceMotion), value: state.destination)
        .background {
            // ⌘↵ saves too, so it never reaches the page under the card.
            Button("Save") { done() }.keyboardShortcut(.return, modifiers: .command).opacity(0).accessibilityHidden(true)
        }
        // After this frame, so a list or a field under it has let go of the keys.
        .onAppear { DispatchQueue.main.async { focus() } }
        .onChange(of: state.shown) { if state.shown { focus() } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(id).card")
    }

    /// Takes the keys at the end of a draft. AppKit selects a field's text as it focuses, so the next key would replace it.
    func focus() {
        focused = true
        DispatchQueue.main.async {
            NSApp.windows.lazy.compactMap { $0.firstResponder as? NSTextView }.first { $0.string == state.text }?.moveToEndOfDocument(nil)
        }
    }

    func chip(_ d: CaptureDestination) -> some View {
        let on = state.destination == d
        return Button { state.destination = d; focused = true } label: {
            HStack(spacing: 6) {
                if let q = d.quadrant { QuadrantGlyph(quadrant: q, size: 13) }
                Text(d.label).font(.system(size: 12.5, weight: on ? .semibold : .medium))
                Text(d.key).font(.mono(10.5)).opacity(0.85)
            }
            .foregroundStyle(on ? d.color : Theme.ink2)
            .padding(.horizontal, 10).frame(height: 28)
            .background(on ? d.tint : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .keyboardShortcut(d.shortcut, modifiers: .command)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("\(id).\(d.rawValue)")
    }

    /// A tag the page adds; a click takes it off.
    func tag(_ t: String) -> some View {
        Button { state.tags.removeAll { $0 == t }; focused = true } label: {
            HStack(spacing: 5) {
                Text("#\(t)").font(.system(size: 12, weight: .medium))
                Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.ink3)
            }
            .foregroundStyle(Theme.ink2)
            .padding(.horizontal, 7).frame(height: 22)
            .background(Theme.chip, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .accessibilityLabel("Remove tag \(t)")
        .accessibilityIdentifier("\(id).tag.\(t)")
    }

    var saveButton: some View {
        Button { done() } label: {
            HStack(spacing: 6) {
                Text(target.action).font(.system(size: 12.5, weight: .semibold))
                Text("↵").font(.mono(12))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 11).frame(height: 28)
            .background(Theme.cobaltFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .accessibilityLabel(target.action)
        .accessibilityIdentifier("\(id).save")
    }

    var prompt: String {
        state.clipboardURL != nil ? "Capture anything, or ↵ to save the clipboard link"
            : state.clipboardMedia ? "Capture anything, or ↵ to save the clipboard image" : "Capture a thought, task or link"
    }

    /// Where ↵ saves: the highlighted chip, or Do when the text says `!do`.
    var target: CaptureDestination { Self.parse(state.text).1 && state.destination == .inbox ? .do : state.destination }

    /// Splits a `!do` word off the text: the rest, and whether it was there.
    static func parse(_ text: String) -> (String, Bool) {
        let rest = text.replacingOccurrences(of: #"(^|\s)!do(?=\s|$)"#, with: "", options: [.regularExpression, .caseInsensitive])
        return (rest.trimmingCharacters(in: .whitespacesAndNewlines), rest != text)
    }

    func done() {
        let (t, task) = Self.parse(state.text)
        let d = target
        guard !t.isEmpty else { return task ? () : captureClipboard(d) }
        withAnimation(Motion.snappy) { model.capture(t, to: d, tags: state.tags) }
        state.text = ""
        onDone(d.toast)
    }

    /// Dropped or attached media goes to the highlighted chip, the typed text naming the task or note (or as the note on
    /// an Inbox capture).
    @discardableResult
    func save(_ providers: [NSItemProvider]) -> Bool {
        let (title, _) = Self.parse(state.text)
        let accepted = MediaDrop.capture(providers, to: target, title: title, tags: state.tags, model: model, done: toast)
        if accepted { state.text = ""; onDone(nil) }
        return accepted
    }

    func attach() {
        let open = NSOpenPanel()
        open.allowedContentTypes = [.image, .movie]
        open.allowsMultipleSelection = true
        open.prompt = "Save"
        state.attaching = true
        open.begin { response in
            MainActor.assumeIsolated {
                state.attaching = false
                if response == .OK { save(open.urls.compactMap { NSItemProvider(contentsOf: $0) }) } else { focused = true }
            }
        }
    }

    /// ↵ on an empty field: the clipboard's link or media, through the share path; otherwise just close.
    func captureClipboard(_ d: CaptureDestination) {
        let target = d == .inbox ? nil : PendingCapture.TaskTarget(title: "", destination: d)
        if let url = state.clipboardURL {
            let stored = model.addCaptures([(PendingCapture(kind: .link, url: url, task: target, tags: state.tags), nil)])
            return onDone(stored.isEmpty ? nil : d.toast)
        }
        if state.clipboardMedia {
            MediaDrop.capture(MediaDrop.pasteboardProviders(), to: d, tags: state.tags, model: model, done: toast)
        }
        onDone(nil)
    }
}

/// The card in the panel: pinned to its top, so more lines grow it downwards.
struct CapturePanelCard: View {
    let model: NookModel
    let state: CaptureState
    let onDone: (String?) -> Void
    let toast: (String) -> Void
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        CaptureField(model: model, state: state, id: "capture-panel", onDone: onDone, toast: toast)
            .scaleEffect(state.shown || reduceMotion ? 1 : 0.96)
            .opacity(state.shown ? 1 : 0)
            .padding(.top, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// The card in the window, over whatever is open. A click outside closes it and keeps the draft.
struct CaptureCard: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear.contentShape(Rectangle())
                .onTapGesture { ui.closeCapture() }
                .accessibilityHidden(true)
            CaptureField(model: model, state: ui.capture, id: "capture", onDone: { message in
                ui.closeCapture()
                if let message { ui.toast(message) }
            }, toast: { ui.toast($0) })
            .padding(.horizontal, 24).padding(.bottom, 18)
        }
    }
}

/// The Inbox's capture button at rest: a pill the rows run under.
struct CapturePill: View {
    @Environment(UIState.self) var ui
    @State var hover = false

    var body: some View {
        Button { ui.openCapture() } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.cobalt)
                Text("Capture").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink)
                Text("⌘N").font(.mono(11)).foregroundStyle(Theme.ink3)
            }
            .padding(.leading, 12).padding(.trailing, 14).frame(height: 38)
            .background(hover ? Theme.subtle : Theme.raised, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.strongLine, lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 12, y: 8)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).clickable()
        .onHover { hover = $0 }
        .padding(.bottom, 18)
        .accessibilityLabel("Capture")
        .accessibilityIdentifier("capture-pill")
    }
}

/// Behind-window blur for the HUD.
struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
