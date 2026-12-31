import AuthenticationServices
import NookKit
import SwiftUI

/// macOS 15 shell: a sidebar (or, collapsed, an icon rail) beside the screen, a unified toolbar with ⌘K,
/// and the Today inspector on the Inbox.
struct RootView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        // A plain HStack rather than a NavigationSplitView: its collapsed state hides the column outright, with no
        // icon rail, and it moved the sidebar toggle with the column.
        HStack(spacing: 0) {
            Sidebar(rail: !ui.sidebarShown)
                .frame(width: ui.sidebarShown ? sidebarWidth : railWidth)
                // The rail is narrower than the traffic lights: it stops under the title band, which stays one colour.
                .background(Theme.sidebar.ignoresSafeArea(edges: ui.sidebarShown ? .all : .bottom))
            Rectangle().fill(Theme.line).frame(width: 1).ignoresSafeArea(edges: ui.sidebarShown ? .all : .bottom)
            mainView
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Theme.surface.ignoresSafeArea())
                // The bar sits in the title bar's band, drawn by SwiftUI rather than as toolbar items: AppKit sent an
                // item that didn't fit to the » menu and left it there, so the controls were one fixed-width item at
                // the leading edge. As an overlay it takes the content's width, so it follows every resize.
                .overlay(alignment: .top) {
                    // Opaque, so scrolled content doesn't show through the title band.
                    TopBar().frame(height: topBarHeight)
                        .background(Theme.surface)
                        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
                        .offset(y: -topBarHeight)
                }
        }
        .background(Theme.surface.ignoresSafeArea())
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        // An empty item keeps the unified toolbar at full height; without any item the band shrinks and clips the
        // top bar drawn into it.
        .toolbar { BandHolder() }
        .navigationTitle(ui.screenTitle)
        .toolbar(removing: .title)
        .overlay(alignment: .topLeading) {
            // Beside the traffic lights whether the sidebar is expanded or a rail, so it never moves on click: centred on
            // them and one button-gap after the zoom button, measured from the window so it follows the OS's metrics.
            let l = lights ?? TrafficLights(zoomMaxX: trafficLightsWidth - 8, midY: topBarHeight / 2, gap: 8)
            SidebarToggle()
                .frame(height: topBarHeight)
                // The symbol carries about 2pt of margin of its own.
                .padding(.leading, l.zoomMaxX + l.gap - SidebarToggle.inset - 2)
                .offset(y: l.midY - topBarHeight / 2 - topBarHeight)
        }
        .background(TrafficLightsReader { lights = $0 })
        .environment(\.openURL, OpenURLAction { ui.open($0, model: model) })
        .environment(\.openTag) { ui.openTag($0) }
        .overlay { if ui.paletteOpen { Palette() } }
        .animation(Motion.snappy, value: ui.paletteOpen)
        .overlay(alignment: .bottom) { Toast() }
        // Images, videos and links dropped anywhere on the window land in the Inbox, as a share does.
        .mediaDrop($dropTargeted, cornerRadius: 10) { providers in
            MediaDrop.capture(providers, to: .inbox, model: model) { ui.toast($0) }
        }
    }

    @State var dropTargeted = false
    @State var lights: TrafficLights?

    @ViewBuilder var mainView: some View {
        switch ui.screen {
        case .inbox: InboxView()
        case .matrix: MatrixView()
        case .notes: NotesView()
        case .library: LibraryView()
        case .scratchpad: ScratchpadView()
        case .tag: TagView()
        }
    }
}

/// The unified title bar's height, which the sidebar's toggle keeps; the top bar fills the same band.
let topBarHeight: CGFloat = 52
/// Where the window's traffic lights end.
let trafficLightsWidth: CGFloat = 80
let sidebarWidth: CGFloat = 224
/// The collapsed sidebar: icons only.
let railWidth: CGFloat = 56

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
    /// Clear space between the button's edge and the glyph.
    static let inset: CGFloat = 6

    var body: some View {
        Button { withAnimation(Motion.snappy) { ui.sidebarShown.toggle() } } label: {
            Image(systemName: "sidebar.leading").font(.system(size: 13.5, weight: .medium)).foregroundStyle(Theme.ink3)
                .padding(.horizontal, Self.inset).frame(height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut("s", modifiers: [.command, .control])
        .help(ui.sidebarShown ? "Collapse sidebar" : "Expand sidebar")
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
        // Collapsed, the bar starts after the narrow rail: clear the traffic lights and the sidebar toggle.
        .padding(.leading, ui.sidebarShown ? 20 : trafficLightsWidth + 28 + 14 - railWidth - 1).padding(.trailing, 14)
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
        case .scratchpad: ScratchpadMoveButton()
        default: EmptyView()
        }
    }

    var inspectorButton: some View {
        let detail = ui.screen != .inbox && ui.selection != nil
        let on = (ui.screen == .inbox && ui.inspectorShown) || detail
        return Button {
            withAnimation(Motion.snappy) {
                if ui.screen == .inbox { ui.inspectorShown.toggle() } else { ui.selection = nil }
            }
        } label: {
            Image(systemName: "sidebar.trailing").font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(on ? Theme.cobalt : Theme.ink3)
                .frame(width: 28, height: 28)
                .background(on ? Theme.cobaltTint : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(ui.screen != .inbox && !detail)
        .help(ui.screen == .inbox ? (ui.inspectorShown ? "Hide the side panel" : "Show the Today panel") : "Close the detail")
        .accessibilityLabel("Side panel")
        .accessibilityIdentifier("toolbar.inspector")
    }

    var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(ui.screenTitle).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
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
        case .matrix: return counted(model.openTasks, "open task")
        case .notes: return counted(model.snapshot.notes.count, "note")
        case .library: return counted(model.snapshot.library.count, "item")
        case .scratchpad:
            guard let pad = model.snapshot.scratchpad else { return "Saves as you type" }
            return "Edited " + Date(timeIntervalSince1970: Double(pad.updatedAt) / 1000).formatted(.relative(presentation: .named))
        case .tag: return counted(model.snapshot.tags.first { $0.name == ui.tag }?.count ?? 0, "item")
        }
    }
}

extension UIState {
    /// The top bar's title: the screen's name, or `#tag` on the tag screen.
    var screenTitle: String { screen == .tag ? "#\(tag ?? "")" : screen.title }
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
    var rail = false
    let libraryKinds: [(Kind, String)] = [(.link, "Links"), (.image, "Images"), (.video, "Videos"), (.text, "Text")]
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        let s = model.snapshot
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    NavRow(icon: "tray", title: "Inbox", count: s.inbox.openCount, active: ui.screen == .inbox, id: "nav.inbox") { go(.inbox) }
                    NavRow(icon: "square.grid.2x2", title: "Matrix", count: model.openTasks, active: ui.screen == .matrix, id: "nav.matrix") { go(.matrix) }
                    NavRow(icon: "doc.text", title: "Notes", count: s.notes.count, active: ui.screen == .notes, id: "nav.notes") { go(.notes) }
                    NavRow(icon: "books.vertical", title: "Library", count: s.library.count, active: ui.screen == .library && ui.libraryKind == nil, id: "nav.library") {
                        go(.library); ui.libraryKind = nil
                    }
                    NavRow(icon: "square.and.pencil", title: "Scratchpad", active: ui.screen == .scratchpad, id: "nav.scratchpad") { go(.scratchpad) }

                    if rail { Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, 10).padding(.horizontal, 6) } else { GroupHeading("Library") }
                    ForEach(libraryKinds, id: \.0) { kind, name in
                        NavRow(icon: Theme.symbol(kind), title: name, count: s.libraryCount(kind), small: true,
                               active: ui.screen == .library && ui.libraryKind == kind, id: "nav.library.\(kind.rawValue)") {
                            go(.library); ui.libraryKind = kind
                        }
                    }

                    // Tags take the place of folders. The rail has no room for their names.
                    if !rail, !s.tags.isEmpty {
                        GroupHeading("Tags")
                        ForEach(s.tags, id: \.name) { tag in
                            NavRow(icon: "number", title: tag.name, count: tag.count, small: true,
                                   active: ui.screen == .tag && ui.tag == tag.name, id: "nav.tag.\(tag.name)") {
                                ui.openTag(tag.name)
                            }
                        }
                    }
                }
                .padding(.horizontal, rail ? 8 : 10)
                .padding(.top, 4)
                .environment(\.sidebarRail, rail)
            }
            .scrollIndicators(.never)
            StatusFooter(rail: rail)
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
    var rail = false

    var body: some View {
        if rail { railBody } else { fullBody }
    }

    /// The rail's footer: the sync dot, or a sign-in button.
    @ViewBuilder var railBody: some View {
        Group {
            if model.connected {
                let offline = model.syncStatus == .offline
                Circle().fill(offline ? Theme.ink3 : (model.syncStatus == .idle || model.syncStatus == .syncing ? Theme.live : Theme.q(.do)))
                    .frame(width: 7, height: 7)
                    .help(offline ? "Offline" : "Synced with \(URL(string: model.serverURL)?.host() ?? model.serverURL), MCP on")
                    .accessibilityLabel(offline ? "MCP offline" : "MCP on")
                    .accessibilityIdentifier("mcp-status")
            } else {
                Button { Task { await model.signIn(with: webAuthenticationSession) } } label: {
                    Image(systemName: "person.crop.circle").font(.system(size: 15)).foregroundStyle(Theme.ink2)
                        .frame(width: 32, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.signingIn)
                .help("Sign in to sync")
                .accessibilityIdentifier("auth.prompt")
            }
        }
        .frame(maxWidth: .infinity).frame(height: 44)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    @ViewBuilder var fullBody: some View {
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
                SyncPill()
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

extension EnvironmentValues {
    /// Set inside the collapsed sidebar: rows show only their icon.
    @Entry var sidebarRail = false
}

struct NavRow: View {
    @Environment(\.sidebarRail) var rail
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
                    Image(systemName: icon).font(.system(size: rail ? 14.5 : (small ? 12.5 : 13.5), weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? Theme.cobalt : (small ? Theme.ink3 : Theme.ink2)).frame(width: 18)
                }
                if !rail { label }
            }
            .padding(.horizontal, rail ? 0 : 10)
            .frame(maxWidth: rail ? .infinity : nil)
            .frame(height: rail ? 34 : (small ? 27 : 31))
            .background(active ? Theme.selection : (hover ? Theme.selection.opacity(0.5) : .clear), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .shadow(color: .black.opacity(active ? 0.05 : 0), radius: 2, y: 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(rail ? (count.map { "\(title) (\($0))" } ?? title) : "")
        .accessibilityLabel(title)
        .accessibilityValue(count.map(String.init) ?? "")
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    @ViewBuilder var label: some View {
        Text(title).font(.system(size: small ? 13 : 13.5, weight: active ? .semibold : (small ? .regular : .medium)))
            .foregroundStyle(active ? Theme.ink : Theme.ink2)
        Spacer()
        if let count {
            Text("\(count)").font(.mono(11.5, active ? .semibold : .regular))
                .foregroundStyle(active ? Theme.cobalt : Theme.ink3)
                .contentTransition(.numericText())
        }
    }
}

struct Toast: View {
    @Environment(UIState.self) var ui
    var body: some View {
        if let message = ui.toastMessage {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark").foregroundStyle(Theme.live)
                    Text(message)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("toast")
                if let undo = ui.toastUndo {
                    Button("Undo") { undo() }
                        .buttonStyle(.plain)
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.surface)
                        .padding(.leading, 4)
                        .help("Undo (⌘Z)")
                        .accessibilityIdentifier("toast.undo")
                }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.surface)
            .padding(.horizontal, 14).frame(height: 36)
            .background(Theme.ink, in: Capsule())
            .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
            .padding(.bottom, 24)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// Where the window's traffic lights sit, in points from the window's top-left.
struct TrafficLights: Equatable {
    var zoomMaxX: CGFloat
    var midY: CGFloat
    /// The space between two of the buttons.
    var gap: CGFloat
}

/// Reads the traffic lights' frames once the view is in a window.
struct TrafficLightsReader: NSViewRepresentable {
    let found: (TrafficLights) -> Void

    func makeNSView(context: Context) -> Probe { Probe(found: found) }
    func updateNSView(_ view: Probe, context: Context) {}

    final class Probe: NSView {
        let found: (TrafficLights) -> Void
        init(found: @escaping (TrafficLights) -> Void) { self.found = found; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak self] in self?.measure() }
        }

        func measure() {
            guard let window, let content = window.contentView,
                  let close = window.standardWindowButton(.closeButton),
                  let mini = window.standardWindowButton(.miniaturizeButton),
                  let zoom = window.standardWindowButton(.zoomButton) else { return }
            func rect(_ b: NSButton) -> CGRect { content.convert(b.convert(b.bounds, to: nil), from: nil) }
            let c = rect(close), m = rect(mini), z = rect(zoom)
            // The content view is flipped or not; measure from its top either way.
            let midY = content.isFlipped ? z.midY : content.bounds.height - z.midY
            found(TrafficLights(zoomMaxX: z.maxX, midY: midY, gap: m.minX - c.maxX))
        }
    }
}
