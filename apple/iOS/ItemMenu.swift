import NookKit
import SwiftUI

/// The long-press menu for any row, drawn by hand to match the Mac's right-click menu: open, copy, done, quadrant,
/// schedule, Inbox and delete. `RootTabs` owns one and draws `RowMenuOverlay`; rows opt in with `.rowMenu(item)`.
@MainActor @Observable
final class RowMenu {
    enum Page { case root, move, schedule }

    var item: Item?
    var anchor: CGRect = .zero
    var page = Page.root

    func show(_ item: Item, at anchor: CGRect) {
        page = .root
        self.anchor = anchor
        withAnimation(Motion.snappy) { self.item = item }
    }

    func close() { withAnimation(Motion.fade) { item = nil } }
}

extension View {
    /// Long-press (or the VoiceOver "Actions" action) opens the row menu under the row.
    func rowMenu(_ item: Item) -> some View { modifier(RowMenuTrigger(item: item)) }
}

struct RowMenuTrigger: ViewModifier {
    @Environment(RowMenu.self) var menu
    let item: Item
    @State var frame: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in menu.show(item, at: frame) })
            .accessibilityAction(named: "Actions") { menu.show(item, at: frame) }
    }
}

/// A dimmed backdrop and the menu card, placed under the pressed row (above it when there's no room), trailing-aligned.
struct RowMenuOverlay: View {
    @Environment(RowMenu.self) var menu
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var size = CGSize(width: 250, height: 300)

    var body: some View {
        GeometryReader { geo in
            if let item = menu.item {
                let screen = geo.frame(in: .global)
                let a = menu.anchor
                let below = a.maxY + 6 + size.height < screen.maxY - 24
                let y = below ? a.maxY + 6 : max(screen.minY + 54, a.minY - 6 - size.height)
                let x = min(max(a.maxX - size.width - 12, screen.minX + 12), screen.maxX - size.width - 12)
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.28)
                        .contentShape(Rectangle())
                        .onTapGesture { menu.close() }
                        .accessibilityLabel("Close menu")
                        .accessibilityAddTraits(.isButton)
                    RowMenuCard(item: item)
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                        .offset(x: x - screen.minX, y: y - screen.minY)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.9, anchor: below ? .topTrailing : .bottomTrailing).combined(with: .opacity))
                }
                .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .sensoryFeedback(.impact(weight: .medium), trigger: menu.item?.id) { _, new in new != nil }
    }
}

struct RowMenuCard: View {
    @Environment(NookModel.self) var model
    @Environment(Toaster.self) var toaster
    @Environment(RowMenu.self) var menu
    @Environment(Router.self) var router
    @Environment(\.openURL) var openURL
    let item: Item

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch menu.page {
            case .root: root
            case .move: move
            case .schedule: schedule
            }
        }
        .padding(.vertical, 6)
        .frame(width: 250)
        .background(Self.fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.strongLine, lineWidth: 0.75))
        .shadow(color: .black.opacity(0.28), radius: 24, y: 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rowMenu")
    }

    /// A step above the row surface, so the card reads as floating in both modes.
    static let fill = Color(light: 0xFFFFFF, dark: 0x2B323E)

    @ViewBuilder var root: some View {
        if item.kind == .link, let url = item.url.flatMap(URL.init(string:)) {
            row("Open in Browser") { openURL(url) }
            row("Copy Link") { copy(url.absoluteString) }
        }
        row("Copy Text") { copy(item.body.isEmpty ? item.title : "\(item.title)\n\n\(item.body)") }
        if item.kind == .task {
            rule
            row(item.isDone ? "Mark as Not Done" : "Mark as Done") { model.toggleDone(item) }
            row("Move to", sub: true) { go(.move) }
            row("Schedule", sub: true) { go(.schedule) }
        }
        if let kind = item.moveKind {
            row(moveLabel(kind)) { model.move(item.id, to: kind); toaster.show(kind == .note ? "Moved to Notes" : "Moved to Library") }
        }
        if item.inboxAt != nil {
            row("Move out of Inbox") { model.file(item.id); toaster.show("Moved out of Inbox") }
        }
        rule
        row("Delete", destructive: true) { model.delete(item.id); toaster.showDeleted("Deleted", model: model) }
    }

    @ViewBuilder var move: some View {
        back("Move to")
        ForEach(Quadrant.allCases.filter { $0 != item.quadrant }, id: \.self) { q in
            row(q.name, dot: Theme.q(q)) { withAnimation(Motion.land) { model.setQuadrant(item.id, q) } }
        }
    }

    @ViewBuilder var schedule: some View {
        back("Schedule")
        row("Today, next free half hour") { model.schedule(item.id, at: nextHalfHour()); toaster.show("Scheduled") }
        row("Tomorrow at 09:00") {
            let cal = model.calendar
            let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()).flatMap { cal.date(bySettingHour: 9, minute: 0, second: 0, of: $0) }
            model.schedule(item.id, at: tomorrow)
            toaster.show("Scheduled")
        }
        // Any date and time: the task's detail, with its date picker.
        row("Pick date & time…") {
            if model.snapshot.scheduled[item.id] == nil { model.schedule(item.id, at: nextHalfHour(calendar: model.calendar)) }
            router.open(item.id)
        }
        if model.snapshot.scheduled[item.id] != nil {
            rule
            row("Clear Schedule", destructive: true) { model.schedule(item.id, at: nil) }
        }
    }

    var rule: some View {
        Rectangle().fill(Theme.strongLine).frame(height: 1).padding(.horizontal, 16).padding(.vertical, 5)
    }

    func back(_ title: String) -> some View {
        Button { go(.root) } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold))
                Text(title).font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.ink2)
        }
        .buttonStyle(RowMenuItemStyle())
        .accessibilityLabel("Back")
    }

    func row(_ title: String, sub: Bool = false, destructive: Bool = false, dot: Color? = nil, action: @escaping () -> Void) -> some View {
        Button {
            if sub { action() } else { menu.close(); action() }
        } label: {
            HStack(spacing: 10) {
                if let dot { Circle().fill(dot).frame(width: 8, height: 8) }
                Text(title).font(.system(size: 16)).lineLimit(1)
                Spacer(minLength: 8)
                if sub { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink2) }
            }
            .foregroundStyle(destructive ? Color.red : Theme.ink)
        }
        .buttonStyle(RowMenuItemStyle())
        .accessibilityIdentifier("rowMenu.\(title)")
    }

    func go(_ page: RowMenu.Page) { withAnimation(Motion.snappy) { menu.page = page } }

    func copy(_ s: String) {
        UIPasteboard.general.string = s
        toaster.show("Copied")
    }
}

/// A menu row: 44pt tall, tinted cobalt while pressed.
struct RowMenuItemStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 14).frame(height: 44)
            .background(configuration.isPressed ? Theme.cobalt.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
    }
}

/// The next half hour from now.
func nextHalfHour(_ now: Date = Date(), calendar: Calendar = .current) -> Date {
    let c = calendar.dateComponents([.hour, .minute], from: now)
    let start = ((c.hour ?? 9) * 60 + (c.minute ?? 0) + 29) / 30 * 30
    return calendar.startOfDay(for: now).addingTimeInterval(TimeInterval(start * 60))
}
