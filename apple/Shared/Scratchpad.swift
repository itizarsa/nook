import NookKit
import SwiftUI
#if os(macOS)
import AppKit
typealias PlatformFont = NSFont
typealias PlatformColor = NSColor
#else
import UIKit
typealias PlatformFont = UIFont
typealias PlatformColor = UIColor
#endif

/// The Scratchpad's text between the editor and the database: edits save after a pause in typing, and a newer
/// copy from sync replaces the text only while nothing is waiting to save.
@MainActor @Observable
final class ScratchpadDraft {
    var text = ""
    @ObservationIgnored var saveTask: Task<Void, Never>?
    @ObservationIgnored var loaded = false

    /// Takes the stored text when the pad opens, or when sync brings a newer copy and nothing is pending.
    func load(_ model: NookModel) {
        let stored = model.snapshot.scratchpad?.body ?? ""
        guard saveTask == nil, stored != text || !loaded else { return }
        loaded = true
        text = stored
    }

    func edited(_ text: String, model: NookModel) {
        self.text = text
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.flush(model)
        }
    }

    /// Saves now (leaving the pad, the app going to the background).
    func flush(_ model: NookModel) {
        saveTask?.cancel()
        saveTask = nil
        if loaded { model.setScratchpad(text) }
    }

    /// Files the text as a note in Notes and clears the pad. False when there was nothing to move.
    func moveToNotes(_ model: NookModel) -> Bool {
        flush(model)
        let body = text
        guard let id = model.moveScratchpadToNotes() else { return false }
        text = ""
        // Saved with its first line as the title; the on-device model, where there is one, names it instead.
        if let saved = model.item(id) { AutoTitle.retitle(id, body: body, fallback: saved.title, model: model) }
        return true
    }
}

/// The Scratchpad page body: one live-markdown editor that saves as you type and opens ready for typing.
struct ScratchpadEditor: View {
    @Environment(NookModel.self) var model
    @Environment(\.scenePhase) var scenePhase
    let draft: ScratchpadDraft
    var fontSize: CGFloat
    var inset: CGSize

    var body: some View {
        LiveMarkdownEditor(text: draft.text, fontSize: fontSize, inset: inset) { draft.edited($0, model: model) }
            .accessibilityIdentifier("scratchpad.editor")
            .onAppear { draft.load(model) }
            .onChange(of: model.snapshot.scratchpad?.body) { draft.load(model) }
            .onChange(of: scenePhase) { _, phase in if phase != .active { draft.flush(model) } }
            .onDisappear { draft.flush(model) }
    }
}

// MARK: Styling

/// Maps `LiveMarkdown` spans to text attributes in the Alcove tokens.
@MainActor
struct LiveMarkdownStyler {
    var size: CGFloat

    var base: [NSAttributedString.Key: Any] {
        let para = NSMutableParagraphStyle()
        para.lineSpacing = size * 0.3
        para.paragraphSpacing = size * 0.25
        return [.font: PlatformFont.systemFont(ofSize: size), .foregroundColor: PlatformColor(Theme.ink), .paragraphStyle: para]
    }

    func apply(to storage: NSTextStorage, selection: NSRange) {
        let full = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.setAttributes(base, range: full)
        let spans = LiveMarkdown.spans(storage.string, selection: selection)
        for span in spans where NSMaxRange(span.range) <= storage.length {
            apply(span.style, to: storage, range: span.range)
        }
        storage.endEditing()
    }

    func apply(_ style: LiveMarkdown.Style, to s: NSTextStorage, range r: NSRange) {
        switch style {
        case .heading(let level):
            let sizes: [CGFloat] = [size + 11, size + 6, size + 2]
            let fontSize = level <= 3 ? sizes[level - 1] : size
            s.addAttribute(.font, value: PlatformFont.systemFont(ofSize: fontSize, weight: level <= 2 ? .bold : .semibold), range: r)
            if level >= 3 { s.addAttribute(.foregroundColor, value: PlatformColor(Theme.ink2), range: r) }
        case .bold: addTrait(bold: true, s, r)
        case .italic: addTrait(bold: false, s, r)
        case .strike:
            s.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: r)
            s.addAttribute(.foregroundColor, value: PlatformColor(Theme.ink3), range: r)
        case .code:
            s.addAttribute(.font, value: PlatformFont.monospacedSystemFont(ofSize: size - 1.5, weight: .regular), range: r)
            s.addAttribute(.backgroundColor, value: PlatformColor(Theme.subtle), range: r)
        case .codeBlock:
            s.addAttribute(.font, value: PlatformFont.monospacedSystemFont(ofSize: size - 1.5, weight: .regular), range: r)
            s.addAttribute(.backgroundColor, value: PlatformColor(Theme.subtle), range: r)
        case .link(let url):
            s.addAttribute(.foregroundColor, value: PlatformColor(Theme.cobalt), range: r)
            if let u = URL(string: url) { s.addAttribute(.link, value: u, range: r) }
        case .quote:
            s.addAttribute(.foregroundColor, value: PlatformColor(Theme.ink2), range: r)
            addTrait(bold: false, s, r)
        case .marker:
            let box = s.attributedSubstring(from: r).string.hasPrefix("[")
            s.addAttribute(.foregroundColor, value: PlatformColor(box ? Theme.cobalt : Theme.ink3), range: r)
            if box { s.addAttribute(.font, value: PlatformFont.monospacedSystemFont(ofSize: size - 1, weight: .medium), range: r) }
        case .done:
            s.addAttribute(.foregroundColor, value: PlatformColor(Theme.ink3), range: r)
            s.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: r)
        case .syntax:
            s.addAttribute(.foregroundColor, value: PlatformColor(Theme.ink3), range: r)
        case .hidden:
            // Collapsed: near-zero width and no ink, so the line reads as rendered text.
            s.addAttribute(.font, value: PlatformFont.systemFont(ofSize: 0.01), range: r)
            s.addAttribute(.foregroundColor, value: PlatformColor.clear, range: r)
        }
    }

    /// Adds bold or italic to whatever font each part of `r` already has (a heading, another emphasis).
    func addTrait(bold: Bool, _ s: NSTextStorage, _ r: NSRange) {
        s.enumerateAttribute(.font, in: r) { value, sub, _ in
            guard let font = value as? PlatformFont else { return }
            #if os(macOS)
            let traits = font.fontDescriptor.symbolicTraits.union(bold ? .bold : .italic)
            let f = NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(traits), size: font.pointSize) ?? font
            #else
            let traits = font.fontDescriptor.symbolicTraits.union(bold ? .traitBold : .traitItalic)
            let f = font.fontDescriptor.withSymbolicTraits(traits).map { UIFont(descriptor: $0, size: font.pointSize) } ?? font
            #endif
            s.addAttribute(.font, value: f, range: sub)
        }
    }
}

// MARK: Editor

#if os(macOS)
/// A TextKit 2 text view that renders markdown as you type, showing syntax only on the lines being edited.
struct LiveMarkdownEditor: NSViewRepresentable {
    let text: String
    var fontSize: CGFloat
    var inset: CGSize
    let onEdit: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        let tv = scroll.documentView as! NSTextView
        // Ticking `[ ]` with a click needs our own mouseDown; swap in the subclass with the same setup.
        let view = CheckboxTextView(frame: tv.frame)
        view.autoresizingMask = tv.autoresizingMask
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.textContainer?.widthTracksTextView = true
        view.minSize = tv.minSize
        view.maxSize = tv.maxSize
        scroll.documentView = view
        view.delegate = context.coordinator
        view.isRichText = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.textContainerInset = inset
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.insertionPointColor = PlatformColor(Theme.cobalt)
        view.linkTextAttributes = [.foregroundColor: PlatformColor(Theme.cobalt), .cursor: NSCursor.pointingHand]
        view.typingAttributes = context.coordinator.styler.base
        view.string = text
        context.coordinator.view = view
        context.coordinator.restyle()
        view.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let view = context.coordinator.view, view.string != text else { return }
        let sel = view.selectedRange()
        view.string = text
        view.setSelectedRange(NSRange(location: min(sel.location, (text as NSString).length), length: 0))
        context.coordinator.restyle()
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: LiveMarkdownEditor
        weak var view: NSTextView?
        var styler: LiveMarkdownStyler { LiveMarkdownStyler(size: parent.fontSize) }
        init(_ parent: LiveMarkdownEditor) { self.parent = parent }

        func restyle() {
            guard let view, let storage = view.textStorage else { return }
            styler.apply(to: storage, selection: view.selectedRange())
            view.typingAttributes = styler.base
        }

        func textDidChange(_ notification: Notification) {
            guard let view else { return }
            restyle()
            parent.onEdit(view.string)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            // Syntax shows on the lines the caret moved to and hides on the ones it left.
            guard let view, !view.hasMarkedText() else { return }
            restyle()
        }
    }
}

/// Clicking a checklist's `[ ]` ticks it, as an undoable edit.
final class CheckboxTextView: NSTextView {
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let index = characterIndexForInsertion(at: point)
        if let toggled = LiveMarkdown.toggleBox(string, at: index), let box = boxRange(near: index),
           shouldChangeText(in: box, replacementString: (toggled as NSString).substring(with: box)) {
            textStorage?.replaceCharacters(in: box, with: (toggled as NSString).substring(with: box))
            didChangeText()
            return
        }
        super.mouseDown(with: event)
    }

    /// The one character between `[` and `]` that a click at `index` toggles.
    func boxRange(near index: Int) -> NSRange? {
        let ns = string as NSString
        let line = ns.lineRange(for: NSRange(location: min(index, ns.length), length: 0))
        let open = ns.range(of: "[", range: line)
        return open.location == NSNotFound ? nil : NSRange(location: open.location + 1, length: 1)
    }
}
#else
/// A TextKit 2 text view that renders markdown as you type, showing syntax only on the lines being edited.
struct LiveMarkdownEditor: UIViewRepresentable {
    let text: String
    var fontSize: CGFloat
    var inset: CGSize
    let onEdit: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: true)
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: inset.height, left: inset.width, bottom: inset.height, right: inset.width)
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .interactive
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.tintColor = PlatformColor(Theme.cobalt)
        view.linkTextAttributes = [.foregroundColor: PlatformColor(Theme.cobalt)]
        view.typingAttributes = context.coordinator.styler.base
        view.text = text
        context.coordinator.view = view
        context.coordinator.restyle()
        view.selectedRange = NSRange(location: (text as NSString).length, length: 0)
        DispatchQueue.main.async { view.becomeFirstResponder() }
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        guard view.text != text else { return }
        let sel = view.selectedRange
        view.text = text
        view.selectedRange = NSRange(location: min(sel.location, (text as NSString).length), length: 0)
        context.coordinator.restyle()
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: LiveMarkdownEditor
        weak var view: UITextView?
        var styling = false
        var styler: LiveMarkdownStyler { LiveMarkdownStyler(size: parent.fontSize) }
        init(_ parent: LiveMarkdownEditor) { self.parent = parent }

        func restyle() {
            guard let view, !styling else { return }
            styling = true
            defer { styling = false }
            styler.apply(to: view.textStorage, selection: view.selectedRange)
            view.typingAttributes = styler.base
        }

        func textViewDidChange(_ view: UITextView) {
            restyle()
            parent.onEdit(view.text)
        }

        func textViewDidChangeSelection(_ view: UITextView) {
            guard view.markedTextRange == nil else { return }
            restyle()
        }
    }
}
#endif
