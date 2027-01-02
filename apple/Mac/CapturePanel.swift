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
        case .inbox: "↵"
        case .do: "⌘1"
        case .plan: "⌘2"
        case .today: "⌘T"
        case .note: "⌘N"
        }
    }
}

/// Holds what the panel's SwiftUI view shows, so presenting can reset and animate it.
@MainActor @Observable
final class CaptureState {
    var text = ""
    var destination = CaptureDestination.inbox
    var shown = false
    /// The clipboard's web URL, which ↵ on an empty field saves as a link.
    var clipboardURL: String?
    /// The clipboard holds an image or a file, which ↵ on an empty field saves.
    var clipboardMedia = false
    var dropTargeted = false
}

/// The frosted ⌘⇧Space launcher. A titled NSPanel can become key, so the field takes typing; as a nonactivating
/// panel it does so without activating Nook, so the main window stays put (and a window manager stays on its
/// workspace) and the app underneath keeps focus when it closes.
@MainActor
final class CapturePanel {
    let panel: NSPanel
    let state = CaptureState()
    var monitor: Any?
    var observer: NSObjectProtocol?

    init(model: NookModel, onCapture: @escaping (String) -> Void) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 680, height: 160),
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
        panel.hasShadow = false // SwiftUI draws the capsule's shadow
        let state = state
        panel.contentView = NSHostingView(rootView: CaptureField(model: model, state: state, onDone: { [weak self] message in
            self?.dismiss()
            if let message { onCapture(message) }
        }, toast: onCapture))
    }

    func present() {
        state.text = ""
        state.destination = .inbox
        let clip = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        state.clipboardURL = (clip.hasPrefix("http://") || clip.hasPrefix("https://")) && !clip.contains(where: \.isWhitespace) ? clip : nil
        state.clipboardMedia = state.clipboardURL == nil && !MediaDrop.pasteboardProviders().isEmpty
        // Centred in the upper third of the screen under the pointer.
        let mouse = NSEvent.mouseLocation
        if let screen = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.maxY - screen.height / 3 - size.height / 2))
        }
        panel.makeKeyAndOrderFront(nil)
        // A click anywhere else closes it: in another app (global monitor), or in Nook (the panel resigns key).
        if monitor == nil {
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.dismiss() }
            }
        }
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if self?.state.shown == true { self?.dismiss() } }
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

struct CaptureField: View {
    let model: NookModel
    @Bindable var state: CaptureState
    let onDone: (String?) -> Void
    /// A toast that may come after the panel closes (media loads off the main thread).
    let toast: (String) -> Void
    @FocusState var focused: Bool
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(Theme.cobaltFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                TextField(prompt, text: $state.text)
                    .textFieldStyle(.plain).font(.system(size: 18))
                    .foregroundStyle(Theme.ink)
                    .focused($focused)
                    .onSubmit { done(state.destination) }
                    .onExitCommand { onDone(nil) }
                    .accessibilityIdentifier("capture-panel.input")
                if state.destination != .inbox {
                    HStack(spacing: 5) {
                        if let q = state.destination.quadrant { QuadrantGlyph(quadrant: q, size: 12) }
                        else { Image(systemName: state.destination == .note ? "doc.text" : "sun.horizon").font(.system(size: 11, weight: .semibold)) }
                        Text(state.destination.label).font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(color(state.destination))
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(tint(state.destination), in: Capsule())
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                    .accessibilityIdentifier("capture-panel.destination")
                }
            }
            .padding(.horizontal, 18).frame(height: 64)
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 8) {
                ForEach(CaptureDestination.allCases, id: \.self) { chip($0) }
                Spacer()
                if state.clipboardURL != nil || state.clipboardMedia {
                    Label(state.clipboardURL != nil ? "Clipboard URL ready" : "Clipboard image ready", systemImage: "paperclip")
                        .font(.system(size: 11.5)).foregroundStyle(Theme.ink3)
                        .help("Press ↵ with the field empty to save it")
                        .accessibilityIdentifier("capture-panel.clipboard")
                }
            }
            .padding(.horizontal, 18).frame(height: 44)
            .background(Theme.canvas.opacity(0.75))
        }
        .frame(width: 640)
        .background(VisualEffect().overlay(Theme.surface.opacity(0.82)))
        .mediaDrop($state.dropTargeted, cornerRadius: 16) { providers in
            let title = state.text.trimmingCharacters(in: .whitespaces)
            let accepted = MediaDrop.capture(providers, to: state.destination, title: title, model: model, done: toast)
            if accepted { state.text = ""; onDone(nil) }
            return accepted
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.strongLine.opacity(0.6), lineWidth: 1))
        .shadow(color: .black.opacity(0.3), radius: 30, y: 16)
        .scaleEffect(state.shown || reduceMotion ? 1 : 0.96)
        .opacity(state.shown ? 1 : 0)
        .animation(Motion.pick(Motion.snappy, reduce: reduceMotion), value: state.destination)
        .padding(20)
        .background {
            // ⌘1, ⌘2, ⌘T, ⌘N pick the destination; ⌘↵ still adds a task in Do.
            ForEach(CaptureDestination.allCases.filter { $0 != .inbox }, id: \.self) { d in
                Button(d.label) { state.destination = state.destination == d ? .inbox : d }
                    .keyboardShortcut(KeyEquivalent(d == .do ? "1" : d == .plan ? "2" : d == .today ? "t" : "n"), modifiers: .command)
            }
            .opacity(0).accessibilityHidden(true)
            Button("Task") { done(.do) }.keyboardShortcut(.return, modifiers: .command).opacity(0).accessibilityHidden(true)
        }
        .onAppear { focused = true }
        .onChange(of: state.shown) { if state.shown { focused = true } }
    }

    func chip(_ d: CaptureDestination) -> some View {
        let on = state.destination == d
        return Button { state.destination = d; focused = true } label: {
            HStack(spacing: 5) {
                if let q = d.quadrant { QuadrantGlyph(quadrant: q, size: 11) }
                Text(d.label).font(.system(size: 12, weight: on ? .semibold : .medium)).foregroundStyle(on ? color(d) : Theme.ink2)
                Text(d.key).font(.mono(10)).foregroundStyle(on ? color(d).opacity(0.85) : Theme.ink3)
            }
            .padding(.horizontal, 9).frame(height: 26)
            .background(on ? tint(d) : Theme.surface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(on ? color(d).opacity(0.4) : Theme.line, lineWidth: 0.75))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("capture-panel.\(d.rawValue)")
    }

    func color(_ d: CaptureDestination) -> Color { d.quadrant.map(Theme.q) ?? Theme.cobalt }
    func tint(_ d: CaptureDestination) -> Color { d.quadrant.map(Theme.qTint) ?? Theme.cobaltTint }

    var prompt: String {
        state.clipboardURL != nil ? "Capture anything, or ↵ to save the clipboard link"
            : state.clipboardMedia ? "Capture anything, or ↵ to save the clipboard image" : "Capture anything"
    }

    func done(_ d: CaptureDestination) {
        // `!do` files it in Do, as in the capture bar; `#tag` words become tags in the store.
        let (t, task) = CaptureBar.parse(state.text)
        let d = task && d == .inbox ? .do : d
        guard !t.isEmpty else { return task ? () : captureClipboard(d) }
        model.capture(t, to: d)
        state.text = ""
        onDone(d.toast)
    }

    /// ↵ on an empty field: the clipboard's link or media, through the share path; otherwise just close.
    func captureClipboard(_ d: CaptureDestination) {
        let target = d == .inbox ? nil : PendingCapture.TaskTarget(title: "", destination: d)
        if let url = state.clipboardURL {
            let stored = model.addCaptures([(PendingCapture(kind: .link, url: url, task: target), nil)])
            return onDone(stored.isEmpty ? nil : d.toast)
        }
        if state.clipboardMedia {
            MediaDrop.capture(MediaDrop.pasteboardProviders(), to: d, model: model, done: toast)
        }
        onDone(nil)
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
