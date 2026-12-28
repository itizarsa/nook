import AuthenticationServices
import NookKit
import SwiftUI

/// macOS 15 shell: a sidebar and a detail column in a `NavigationSplitView`, a unified toolbar with ⌘K,
/// and the Today inspector on the Inbox.
struct RootView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        let columns = Binding<NavigationSplitViewVisibility>(
            get: { ui.sidebarShown ? .all : .detailOnly },
            set: { v in ui.sidebarShown = v != .detailOnly })
        NavigationSplitView(columnVisibility: columns) {
            Sidebar()
                .background(Theme.sidebar.ignoresSafeArea())
                .navigationSplitViewColumnWidth(min: 200, ideal: 224, max: 280)
                // Our own toggle, pinned beside the traffic lights, so it doesn't jump when the sidebar collapses.
                .toolbar(removing: .sidebarToggle)
        } detail: {
            mainView
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Theme.surface.ignoresSafeArea())
                // The bar sits in the title bar's band, drawn by SwiftUI rather than as toolbar items: AppKit sent an
                // item that didn't fit to the » menu and left it there, so the controls were one fixed-width item at
                // the leading edge. As an overlay it takes the content's width, so it follows every resize.
                .overlay(alignment: .top) { TopBar().frame(height: topBarHeight).offset(y: -topBarHeight) }
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            // An empty item keeps the unified toolbar at full height now the system sidebar toggle is gone;
            // without any item the band shrinks and clips the top bar drawn into it.
            .toolbar { BandHolder() }
            .navigationTitle(ui.screen.title)
            .toolbar(removing: .title)
        }
        .environment(\.openURL, OpenURLAction { ui.open($0, model: model) })
        .overlay { if ui.paletteOpen { Palette() } }
        .animation(Motion.snappy, value: ui.paletteOpen)
        .overlay(alignment: .bottom) { Toast() }
        .overlay(alignment: .topLeading) {
            SidebarToggle().frame(height: topBarHeight).padding(.leading, trafficLightsWidth).offset(y: -topBarHeight)
        }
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

/// The unified title bar's height, which the sidebar's toggle keeps; the top bar fills the same band.
let topBarHeight: CGFloat = 52
/// Where the window's traffic lights end; the sidebar toggle sits right after them.
let trafficLightsWidth: CGFloat = 80

/// An invisible toolbar item: the band keeps its height only while the toolbar has an item.
struct BandHolder: ToolbarContent {
    var body: some ToolbarContent {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            item.sharedBackgroundVisibility(.hidden)
        } else {
            item
        }
        #else
        item
        #endif
    }

    var item: some ToolbarContent {
        ToolbarItem(placement: .navigation) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
    }
}

struct SidebarToggle: View {
    @Environment(UIState.self) var ui
    var body: some View {
        Button { withAnimation(Motion.snappy) { ui.sidebarShown.toggle() } } label: {
            Image(systemName: "sidebar.leading").font(.system(size: 13.5, weight: .medium)).foregroundStyle(Theme.ink3)
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut("s", modifiers: [.command, .control])
        .help(ui.sidebarShown ? "Hide sidebar" : "Show sidebar")
        .accessibilityLabel("Sidebar")
        .accessibilityIdentifier("toolbar.sidebar")
    }
}

/// The title bar's band: the title, the screen's own controls (Inbox scope, Library kinds), then the ⌘K field and the
/// Today toggle at the trailing edge, so no screen spends a row of its own on controls under an empty bar.
struct TopBar: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @State var width: CGFloat = 0

    var body: some View {
        HStack(spacing: 16) {
            title.layoutPriority(-1)
            accessory
            Spacer(minLength: 0)
            // ⌘K both searches and captures; the quick-capture panel stays on ⌘⇧Space and in the File menu.
            SearchField().frame(minWidth: 170, maxWidth: 260)
            inspectorButton
        }
        // Collapsed, the bar starts at the window's edge: clear the traffic lights and the sidebar toggle.
        .padding(.leading, ui.sidebarShown ? 20 : trafficLightsWidth + 28 + 14).padding(.trailing, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
        // Without it, VoiceOver reads every control as the screen title after the screen changes.
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder var accessory: some View {
        switch ui.screen {
        case .inbox:
            ScopeBar(inbox: model.snapshot.inbox)
            // The quadrant readout only where it fits beside the scope and the ⌘K field.
            if width > 900 { LoadReadout(inbox: model.snapshot.inbox) }
        case .library: LibraryKindBar()
        default: EmptyView()
        }
    }

    var inspectorButton: some View {
        let on = ui.screen == .inbox && ui.inspectorShown
        return Button { withAnimation(Motion.snappy) { ui.inspectorShown.toggle() } } label: {
            Image(systemName: "sidebar.trailing").font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(on ? Theme.cobalt : Theme.ink3)
                .frame(width: 28, height: 28)
                .background(on ? Theme.cobaltTint : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(ui.screen != .inbox)
        .help("Show the Today panel")
        .accessibilityLabel("Today panel")
        .accessibilityIdentifier("toolbar.inspector")
    }

    var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(ui.screen.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                .fixedSize()
                .accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.system(size: 12.5)).foregroundStyle(Theme.ink3).lineLimit(1)
                .accessibilityIdentifier("toolbar.subtitle")
        }
    }

    var subtitle: String {
        let today = Clock.now
        switch ui.screen {
        case .inbox: return today.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        case .today: return "\(model.selectedDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) · \(hourText(Clock.minutes))"
        case .matrix: return counted(model.openTasks, "open task")
        case .notes: return counted(model.snapshot.notes.count, "note")
        case .library: return counted(model.snapshot.library.count, "item")
        }
    }
}

let sidePanelWidth: CGFloat = 332

extension View {
    /// A panel at the trailing edge of the content, laid out by SwiftUI in an `HStack` rather than as an `.inspector`.
    /// An inspector opened at run time keeps the content's width and takes its own from the window; in a window too
    /// narrow for that (~1000pt) it pushed the sidebar under its minimum and the panel off the window's edge, and on
    /// the macOS 15 runner the app died opening a Library card. Here the content just narrows.
    func sidePanel<Panel: View>(_ shown: Bool, @ViewBuilder panel: () -> Panel) -> some View {
        HStack(spacing: 0) {
            self.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            if shown {
                Rectangle().fill(Theme.line).frame(width: 1).ignoresSafeArea()
                panel()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .frame(width: sidePanelWidth)
                    .background(Theme.inspector.ignoresSafeArea())
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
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
                Text("Search, or capture anything").font(.system(size: 12.5)).lineLimit(1)
                Spacer(minLength: 8)
                Keycap(text: "⌘K")
            }
            .foregroundStyle(Theme.ink3)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity).frame(height: 30)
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
                }
                Text(title).font(.system(size: small ? 13 : 13.5, weight: active ? .semibold : (small ? .regular : .medium)))
                    .foregroundStyle(active ? Theme.ink : Theme.ink2)
                Spacer()
                if let count {
                    Text("\(count)").font(.mono(11.5, active ? .semibold : .regular))
                        .foregroundStyle(active ? Theme.cobalt : Theme.ink3)
                        .contentTransition(.numericText())
                }
            }
            .padding(.horizontal, 10)
            .frame(height: small ? 27 : 31)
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
