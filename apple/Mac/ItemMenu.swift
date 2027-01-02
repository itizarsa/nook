import AppKit
import NookKit
import SwiftUI

/// One action in an item's menu.
struct MenuEntry: Identifiable {
    var id: String { title }
    let title: String
    let icon: String
    var shortcut: String?
    var destructive = false
    /// Drawn as the quadrant's glyph in place of `icon`.
    var quadrant: Quadrant?
    var checked = false
    let run: () -> Void
}

/// The row menu's actions for an item, in sections: open, copy, the task's done, quadrant and schedule, the Inbox,
/// then delete on its own.
@MainActor func itemMenuSections(_ item: Item, model: NookModel, ui: UIState, showOpen: Bool = true) -> [[MenuEntry]] {
    var first: [MenuEntry] = []
    if showOpen {
        first.append(MenuEntry(title: "Open", icon: "rectangle.portrait.on.rectangle.portrait", shortcut: "↵") {
            withAnimation(Motion.snappy) { ui.show(item.id, model: model) }
        })
    }
    if item.kind == .link, let url = item.url.flatMap(URL.init(string:)) {
        first.append(MenuEntry(title: "Open in Browser", icon: "safari", shortcut: "⌘O") { openExternally(url) })
        first.append(MenuEntry(title: "Copy Link", icon: "link") { copyToPasteboard(url.absoluteString, ui: ui) })
    }
    first.append(MenuEntry(title: "Copy Text", icon: "doc.on.doc") {
        copyToPasteboard(item.copyText, ui: ui)
    })
    var sections = [first]
    if item.kind == .task {
        sections.append([MenuEntry(title: item.isDone ? "Mark as Not Done" : "Mark as Done",
                                   icon: item.isDone ? "circle" : "checkmark.circle", shortcut: "⌘D") { model.toggleDone(item) }])
        sections.append(Quadrant.allCases.filter { $0 != item.quadrant }.map { q in
            MenuEntry(title: "Move to \(q.name)", icon: "circle", quadrant: q) {
                withAnimation(Motion.land) { model.setQuadrant(item.id, q) }
            }
        })
        var schedule = [
            MenuEntry(title: "Schedule Next Free Half Hour", icon: "clock") {
                ui.scheduleToday(item.id, model: model)
            },
            MenuEntry(title: "Schedule Tomorrow at 09:00", icon: "sunrise") {
                let cal = model.calendar
                model.schedule(item.id, at: cal.date(byAdding: .day, value: 1, to: Date()).flatMap { cal.date(bySettingHour: 9, minute: 0, second: 0, of: $0) })
                ui.toast("Scheduled")
            },
        ]
        if model.snapshot.scheduled[item.id] != nil {
            schedule.append(MenuEntry(title: "Clear Schedule", icon: "calendar.badge.minus") { model.schedule(item.id, at: nil) })
        }
        sections.append(schedule)
    }
    if item.inboxAt != nil {
        sections.append([MenuEntry(title: "Move out of Inbox", icon: "archivebox", shortcut: item.canMoveOut ? "E" : nil) { ui.moveOut([item.id], model: model) }])
    }
    sections.append([MenuEntry(title: "Delete", icon: "trash", shortcut: "⌫", destructive: true) { ui.delete(item.id, model: model) }])
    return sections
}

extension View {
    /// The item's menu on right-click or control-click, drawn in the app's style; its actions also reach VoiceOver.
    func itemMenu(_ item: Item) -> some View { modifier(ItemMenuModifier(item: item)) }
}

struct ItemMenuModifier: ViewModifier {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item

    func body(content: Content) -> some View {
        content
            .overlay {
                SecondaryClick { point in
                    if ui.picked.count >= 2 && ui.picked.contains(item.id) {
                        MenuPanel.shared.show(pickedMenuSections(ui.pickedIDs(model), model: model, ui: ui), at: point)
                        return
                    }
                    // Outside the selection, the menu is the row's own, as in Finder.
                    ui.clearPicked()
                    ui.highlight = item.id
                    MenuPanel.shared.show(itemMenuSections(item, model: model, ui: ui), at: point)
                }
                .accessibilityHidden(true)
            }
            .accessibilityActions {
                ForEach(itemMenuSections(item, model: model, ui: ui).flatMap { $0 }) { e in
                    Button(e.title, action: e.run)
                }
            }
    }
}

/// A transparent view that takes only right-clicks and control-clicks, reporting them in screen coordinates. Every
/// other event passes through to the views under it.
struct SecondaryClick: NSViewRepresentable {
    let action: (NSPoint) -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ view: CatcherView, context: Context) { view.action = action }

    final class CatcherView: NSView {
        var action: ((NSPoint) -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let e = NSApp.currentEvent else { return nil }
            let secondary = e.type == .rightMouseDown || (e.type == .leftMouseDown && e.modifierFlags.contains(.control))
            return secondary ? super.hitTest(point) : nil
        }

        override func rightMouseDown(with event: NSEvent) { fire(event) }
        override func mouseDown(with event: NSEvent) {
            if event.modifierFlags.contains(.control) { fire(event) } else { super.mouseDown(with: event) }
        }
        override func menu(for event: NSEvent) -> NSMenu? { nil }

        func fire(_ event: NSEvent) {
            guard let window else { return }
            action?(window.convertPoint(toScreen: event.locationInWindow))
        }
    }
}

// MARK: Panel

/// Holds the open menu's entries and the keyboard's pick, so the view and the key monitor share them.
@MainActor @Observable
final class MenuModel {
    var sections: [[MenuEntry]] = []
    var index: Int?
    var flat: [MenuEntry] { sections.flatMap { $0 } }
}

/// The custom right-click menu: a borderless panel at the click point. ↑/↓ pick, ↵ runs, esc or a click outside
/// closes.
@MainActor
final class MenuPanel {
    static let shared = MenuPanel()

    final class Panel: NSPanel {
        override var canBecomeKey: Bool { true }
    }

    let panel: Panel
    let state = MenuModel()
    var monitors: [Any] = []
    var observer: NSObjectProtocol?
    weak var parent: NSWindow?

    init() {
        panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false // SwiftUI draws it
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        let state = state
        panel.contentView = NSHostingView(rootView: MenuView(state: state) { [weak self] entry in self?.pick(entry) })
    }

    var isShown: Bool { panel.isVisible }

    /// Drops the menu from a button, left edges aligned.
    func show(_ sections: [[MenuEntry]], under anchor: ScreenAnchor.Holder) {
        guard let view = anchor.view, let window = view.window else { return }
        let r = window.convertToScreen(view.convert(view.bounds, to: nil))
        // `MenuView` keeps 16pt beside it and 6pt above for its shadow.
        show(sections, at: NSPoint(x: r.minX - 16, y: r.minY + 2))
    }

    func show(_ sections: [[MenuEntry]], at point: NSPoint) {
        close()
        parent = NSApp.keyWindow
        state.sections = sections.filter { !$0.isEmpty }
        state.index = nil
        guard let view = panel.contentView else { return }
        let size = view.fittingSize
        // Top-left at the click, kept on the screen.
        let screen = NSScreen.screens.first { $0.frame.contains(point) }?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        var origin = NSPoint(x: point.x, y: point.y - size.height)
        if origin.x + size.width > screen.maxX { origin.x = point.x - size.width }
        if origin.y < screen.minY { origin.y = point.y }
        origin.x = max(screen.minX, origin.x)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.makeKeyAndOrderFront(nil)
        monitors = [Any?](arrayLiteral:
            NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] e in self?.key(e) ?? e },
            NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] e in
                if e.window !== self?.panel { self?.close() }
                return e
            },
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            }
        ).compactMap { $0 }
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    func close() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        parent?.makeKey()
    }

    func pick(_ entry: MenuEntry) {
        close()
        entry.run()
    }

    func key(_ e: NSEvent) -> NSEvent? {
        guard panel.isVisible else { return e }
        let flat = state.flat
        switch Int(e.keyCode) {
        case 125: // ↓
            state.index = state.index.map { min($0 + 1, flat.count - 1) } ?? 0
        case 126: // ↑
            state.index = state.index.map { max($0 - 1, 0) } ?? flat.count - 1
        case 36, 76: // ↵
            if let i = state.index, flat.indices.contains(i) { pick(flat[i]) }
        case 53: // esc
            close()
        default:
            return e
        }
        return nil
    }
}

/// Put behind a button, tells `MenuPanel` where the button is on screen.
struct ScreenAnchor: NSViewRepresentable {
    @MainActor final class Holder { weak var view: NSView? }
    let holder: Holder
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) { holder.view = view }
}

struct MenuView: View {
    @Bindable var state: MenuModel
    let pick: (MenuEntry) -> Void

    var body: some View {
        let flat = state.flat
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(state.sections.enumerated()), id: \.offset) { s, section in
                if s > 0 { Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, 4).padding(.horizontal, 6) }
                ForEach(section) { entry in
                    let i = flat.firstIndex { $0.id == entry.id }
                    MenuRow(entry: entry, on: i != nil && state.index == i) { pick(entry) }
                        .onHover { if $0 { state.index = i } else if state.index == i { state.index = nil } }
                }
            }
        }
        .padding(5)
        .frame(minWidth: 210)
        .fixedSize()
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.strongLine, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
        .shadow(color: .black.opacity(0.28), radius: 14, y: 8)
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 22)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("item-menu")
    }
}

struct MenuRow: View {
    let entry: MenuEntry
    let on: Bool
    let action: () -> Void

    var body: some View {
        let color = entry.destructive ? Theme.q(.do) : Theme.ink
        Button(action: action) {
            HStack(spacing: 9) {
                Group {
                    if let q = entry.quadrant {
                        QuadrantGlyph(quadrant: q, size: 13)
                    } else {
                        Image(systemName: entry.icon).font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(entry.destructive ? color : Theme.ink2)
                    }
                }
                .frame(width: 16)
                Text(entry.title).font(.system(size: 13, weight: entry.checked ? .semibold : .regular)).foregroundStyle(color)
                Spacer(minLength: 18)
                if entry.checked {
                    Image(systemName: "checkmark").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Theme.cobalt)
                        .accessibilityLabel("Current")
                }
                if let shortcut = entry.shortcut {
                    Text(shortcut).font(.mono(11)).foregroundStyle(Theme.ink3)
                }
            }
            .padding(.horizontal, 8).frame(height: 26)
            .background(on ? (entry.destructive ? Theme.qTint(.do) : Theme.subtle) : .clear,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .accessibilityIdentifier("menu.\(entry.title)")
    }
}
