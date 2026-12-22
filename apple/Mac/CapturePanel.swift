import AppKit
import Carbon.HIToolbox
import NookKit
import SwiftUI

/// Global ⌘⇧Space through Carbon's RegisterEventHotKey (no Accessibility permission needed).
final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    let action: () -> Void

    init(keyCode: Int = kVK_Space, modifiers: Int = cmdKey | shiftKey, action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, user in
            guard let user else { return OSStatus(noErr) }
            let me = Unmanaged<HotKey>.fromOpaque(user).takeUnretainedValue()
            DispatchQueue.main.async { me.action() }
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

/// The floating quick-capture panel. A titled NSPanel can become key, so the field takes typing.
@MainActor
final class CapturePanel {
    let panel: NSPanel

    init(model: NookModel, onCapture: @escaping (String) -> Void) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 64),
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
        panel.contentView = NSHostingView(rootView: CaptureField(model: model, onDone: { [weak panel] message in
            panel?.orderOut(nil)
            if let message { onCapture(message) }
        }))
    }

    func present() {
        panel.center()
        panel.setFrameOrigin(NSPoint(x: panel.frame.minX, y: panel.frame.minY + 160))
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}

struct CaptureField: View {
    let model: NookModel
    let onDone: (String?) -> Void
    @State var text = ""
    @FocusState var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").foregroundStyle(Theme.ink3)
            TextField("Capture anything", text: $text)
                .textFieldStyle(.plain).font(.system(size: 17))
                .focused($focused)
                .onSubmit { done(asTask: false) }
                .onExitCommand { onDone(nil) }
                .accessibilityIdentifier("capture-panel.input")
            Button("Task") { done(asTask: true) }
                .keyboardShortcut(.return, modifiers: .command)
                .opacity(0).frame(width: 0)
            Text("↵ Inbox · ⌘↵ Do").font(.system(size: 11.5)).foregroundStyle(Theme.ink3)
        }
        .padding(.horizontal, 18)
        .frame(width: 560, height: 64)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .onAppear { focused = true }
    }

    func done(asTask: Bool) {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return onDone(nil) }
        model.capture(t, asTask: asTask)
        text = ""
        onDone(asTask ? "Added to Do" : "Captured to Inbox")
    }
}
