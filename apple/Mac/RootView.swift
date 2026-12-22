import AuthenticationServices
import NookKit
import SwiftUI

/// macOS 15 shell: a sidebar and a detail column in a `NavigationSplitView`, a unified toolbar with ⌘K,
/// and the Today inspector on the Inbox.
struct RootView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @State var columns = NavigationSplitViewVisibility.all
    @State var detailWidth: CGFloat = 900

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 200, ideal: 224, max: 280)
        } detail: {
            mainView
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Theme.surface)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { detailWidth = $0 }
                .toolbar { MainToolbar(width: detailWidth) }
                .navigationTitle(ui.screen.title)
                .toolbar(removing: .title)
        }
        .environment(\.openURL, OpenURLAction { ui.open($0, model: model) })
        .overlay { if ui.paletteOpen { Palette() } }
        .animation(Motion.snappy, value: ui.paletteOpen)
        .overlay(alignment: .bottom) { Toast() }
    }

    @ViewBuilder var mainView: some View {
        switch ui.screen {
        case .inbox: InboxView()
        case .today: TodayScreen()
        case .matrix: MatrixView()
        case .notes: NotesView()
        case .library: LibraryView()
        }
    }
}

struct MainToolbar: ToolbarContent {
    /// The detail column's width. The title and ⌘K field share one leading item spanning it, so the field
    /// sits centred over the content on every macOS (a principal item can be dropped beside an inspector).
    let width: CGFloat
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.openWindow) var openWindow

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            let trailing: CGFloat = ui.screen == .inbox && ui.inspectorShown ? 24 : 170
            HStack(spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(ui.screen.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle).font(.system(size: 12.5)).foregroundStyle(Theme.ink3).lineLimit(1)
                        .accessibilityIdentifier("toolbar.subtitle")
                }
                .fixedSize()
                Spacer(minLength: 0)
                SearchField()
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(width: max(width - trailing - 40, 420))
        }
        .plainToolbarItem()

        ToolbarItem(placement: .primaryAction) {
            Button { NSApp.delegate.flatMap { $0 as? AppDelegate }?.showCapturePanel() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus").font(.system(size: 12, weight: .semibold))
                    Text("Capture").font(.system(size: 12.5, weight: .medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10).frame(height: 28)
                .background(Theme.cobalt, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Quick capture (⌘⇧Space)")
            .accessibilityIdentifier("toolbar.capture")
        }
        .plainToolbarItem()

        ToolbarItem(placement: .primaryAction) {
            @Bindable var ui = ui
            Button { withAnimation(Motion.snappy) { ui.inspectorShown.toggle() } } label: {
                Image(systemName: "sidebar.trailing").font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(ui.screen == .inbox && ui.inspectorShown ? Theme.cobalt : Theme.ink3)
                    .frame(width: 28, height: 28)
                    .background(ui.screen == .inbox && ui.inspectorShown ? Theme.cobaltTint : .clear, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(ui.screen != .inbox)
            .help("Show the Today panel")
            .accessibilityLabel("Today panel")
            .accessibilityIdentifier("toolbar.inspector")
        }
        .plainToolbarItem()
    }

    var subtitle: String {
        let today = Clock.now
        switch ui.screen {
        case .inbox: return today.longDay.replacingOccurrences(of: " ", with: " ")
        case .today: return "\(model.selectedDate.longDay) · \(hourText(Clock.minutes))"
        case .matrix: return "\(model.openTasks) open tasks · Drag across axes to reprioritise"
        case .notes: return "\(model.snapshot.notes.count) notes"
        case .library: return "Full copies of everything you share in"
        }
    }
}

extension ToolbarContent {
    /// No Liquid Glass plate behind our own drawn controls on macOS 26+; macOS 15 draws none anyway.
    @ToolbarContentBuilder
    func plainToolbarItem() -> some ToolbarContent {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            self.sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

/// "Search, or capture anything ⌘K" in the toolbar; opens the palette.
struct SearchField: View {
    @Environment(UIState.self) var ui
    @State var hover = false

    var body: some View {
        Button { ui.paletteOpen = true } label: {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium))
                Text("Search, or capture anything").font(.system(size: 12.5))
                Spacer(minLength: 8)
                Keycap(text: "⌘K")
            }
            .foregroundStyle(Theme.ink3)
            .padding(.horizontal, 10)
            .frame(width: 310, height: 30)
            .background(hover ? Theme.line : Theme.subtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.75))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.snappy) { hover = h } }
        .accessibilityIdentifier("cmdk")
        .accessibilityLabel("Search, or capture anything")
    }
}

struct Sidebar: View {
    let libraryKinds: [(Kind, String)] = [(.link, "Links"), (.image, "Images"), (.video, "Videos"), (.text, "Text")]
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        let s = model.snapshot
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    NavRow(icon: "tray", title: "Inbox", count: s.inbox.openCount, active: ui.screen == .inbox, id: "nav.inbox") { go(.inbox) }
                    NavRow(icon: "sun.horizon", title: "Today", active: ui.screen == .today, id: "nav.today") { go(.today) }
                    NavRow(icon: "square.grid.2x2", title: "Matrix", count: model.openTasks, active: ui.screen == .matrix, id: "nav.matrix") { go(.matrix) }
                    NavRow(icon: "doc.text", title: "Notes", count: s.notes.count, active: ui.screen == .notes, id: "nav.notes") { go(.notes) }
                    NavRow(icon: "books.vertical", title: "Library", count: s.library.count, active: ui.screen == .library && ui.libraryKind == nil, id: "nav.library") {
                        go(.library); ui.libraryKind = nil
                    }

                    GroupHeading("Quadrants")
                    ForEach(Quadrant.allCases, id: \.self) { q in
                        NavRow(quadrant: q, title: q.name, count: s.openCount(q), active: false, id: "nav.quadrant.\(q.rawValue)") { go(.matrix) }
                    }

                    GroupHeading("Library")
                    ForEach(libraryKinds, id: \.0) { kind, name in
                        NavRow(icon: Theme.symbol(kind), title: name, count: s.libraryCount(kind), small: true,
                               active: ui.screen == .library && ui.libraryKind == kind, id: "nav.library.\(kind.rawValue)") {
                            go(.library); ui.libraryKind = kind
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 4)
            }
            .scrollIndicators(.never)
            StatusFooter()
        }
    }

    func go(_ screen: UIState.Screen) {
        guard ui.screen != screen else { return }
        withAnimation(Motion.snappy) { ui.screen = screen }
    }
}

/// Server and "MCP" at the foot of the sidebar; signs in when signed out.
struct StatusFooter: View {
    @Environment(NookModel.self) var model
    @Environment(\.webAuthenticationSession) var webAuthenticationSession

    var body: some View {
        let host = URL(string: model.serverURL)?.host() ?? model.serverURL
        HStack(spacing: 7) {
            if model.signingIn && !model.connected {
                ProgressView().controlSize(.mini)
                Text("Finish signing in in your browser").font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.ink2).lineLimit(1)
                Spacer(minLength: 0)
                Button("Cancel") { BrowserSignIn.shared.cancel() }
                    .buttonStyle(.plain).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.cobalt)
                    .accessibilityIdentifier("auth.cancel")
            } else if !model.connected {
                Button {
                    Task { await model.signIn(with: webAuthenticationSession) }
                } label: {
                    HStack(spacing: 7) {
                        Circle().strokeBorder(Theme.ink3, lineWidth: 1.2).frame(width: 7, height: 7)
                        Text("Sign in to sync").font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.ink2)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.cobalt)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Sign in with Google to sync and turn on MCP")
                .accessibilityIdentifier("auth.prompt")
            } else {
                let offline = model.syncStatus == .offline
                Circle().fill(offline ? Theme.ink3 : Theme.live).frame(width: 6.5, height: 6.5)
                Text(host).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.ink2).lineLimit(1)
                Spacer(minLength: 0)
                Text("MCP").font(.mono(10, .semibold)).foregroundStyle(offline ? Theme.ink3 : Theme.live)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background((offline ? Theme.ink3 : Theme.live).opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                    .help(model.serverURL + "/mcp")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(offline ? "MCP offline" : "MCP on")
                    .accessibilityIdentifier("mcp-status")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

struct GroupHeading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold)).tracking(0.6)
            .foregroundStyle(Theme.ink3)
            .padding(.horizontal, 10).padding(.top, 20).padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

struct NavRow: View {
    var icon: String? = nil
    var quadrant: Quadrant? = nil
    let title: String
    var count: Int? = nil
    var small = false
    let active: Bool
    let id: String
    let action: () -> Void
    @State var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if let icon {
                    Image(systemName: icon).font(.system(size: small ? 12.5 : 13.5, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? Theme.cobalt : (small ? Theme.ink3 : Theme.ink2)).frame(width: 18)
                } else if let quadrant {
                    QuadrantGlyph(quadrant: quadrant, size: 13).frame(width: 18)
                }
                Text(title).font(.system(size: small || quadrant != nil ? 13 : 13.5, weight: active ? .semibold : (small ? .regular : .medium)))
                    .foregroundStyle(active ? Theme.ink : Theme.ink2)
                Spacer()
                if let count {
                    Text("\(count)").font(.mono(11.5, active ? .semibold : .regular))
                        .foregroundStyle(active ? Theme.cobalt : Theme.ink3)
                        .contentTransition(.numericText())
                }
            }
            .padding(.horizontal, 10)
            .frame(height: quadrant != nil ? 28 : (small ? 27 : 31))
            .background(active ? Theme.selection : (hover ? Theme.selection.opacity(0.5) : .clear), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .shadow(color: .black.opacity(active ? 0.05 : 0), radius: 2, y: 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel(title)
        .accessibilityValue(count.map(String.init) ?? "")
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

struct Toast: View {
    @Environment(UIState.self) var ui
    var body: some View {
        if let message = ui.toastMessage {
            HStack(spacing: 8) {
                Image(systemName: "checkmark").foregroundStyle(Theme.live)
                Text(message)
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.surface)
            .padding(.horizontal, 14).frame(height: 36)
            .background(Theme.ink, in: Capsule())
            .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
            .padding(.bottom, 24)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityIdentifier("toast")
        }
    }
}
