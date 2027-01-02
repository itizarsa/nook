import AuthenticationServices
import NookKit
import SwiftUI

/// The shell: a sidebar (or, collapsed, an icon rail) beside the screen, a unified toolbar with ⌘K. Items open in a
/// peek sheet over the list, or as a full page in its place; the Inbox floats a capture pill at its foot.
struct RootView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.openWindow) var openWindow
    @Environment(\.accessibilityReduceMotion) var reduceMotion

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
                .overlay(alignment: .bottom) {
                    if ui.screen == .inbox && ui.page == nil {
                        if ui.picked.count >= 2 {
                            SelectionBar().transition(.move(edge: .bottom).combined(with: .opacity))
                        } else if !ui.capture.shown {
                            CapturePill().transition(.opacity)
                        }
                    }
                }
                .overlay {
                    if let id = ui.selection, let item = model.item(id), item.deletedAt == nil {
                        // Over a full page (a mention opened from a note) there's no list to step through.
                        PeekSheet(item: item, ids: ui.page == nil ? ui.listIDs(model) : [id])
                    }
                }
                .overlay {
                    if ui.capture.shown {
                        CaptureCard().transition(reduceMotion ? .opacity : .scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                    }
                }
                .animation(Motion.pick(Motion.land, reduce: reduceMotion), value: ui.capture.shown)
                .animation(Motion.snappy, value: ui.selection)
                .animation(Motion.snappy, value: ui.picked.count >= 2)
                .background(Theme.surface.ignoresSafeArea())
                // The bar sits in the title bar's band, drawn by SwiftUI rather than as toolbar items: AppKit sent an
                // item that didn't fit to the » menu and left it there, so the controls were one fixed-width item at
                // the leading edge. As an overlay it takes the content's width, so it follows every resize.
                .overlay(alignment: .top) {
                    // Opaque, so scrolled content doesn't show through the title band.
                    TopBar().frame(height: topBarHeight).zIndex(1)
                        .background(Theme.surface)
                        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
                        .offset(y: -topBarHeight)
                }
        }
        .background(Theme.surface.ignoresSafeArea())
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        // The sidebar toggle is the toolbar's one item, so AppKit places it beside the traffic lights and gives it a
        // real hit area. Drawn in the band as an overlay, its clicks often fell to the title bar and took several
        // tries. The item also keeps the unified toolbar at full height for the top bar drawn into it.
        .toolbar { SidebarToggleItem() }
        .navigationTitle(ui.screenTitle)
        .toolbar(removing: .title)
        .onAppear { ui.openMainWindow = { [openWindow] in openWindow(id: "main") } }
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

    @ViewBuilder var mainView: some View {
        if let id = ui.page, let item = model.item(id), item.deletedAt == nil {
            FullPage(item: item)
        } else {
            screenView
        }
    }

    @ViewBuilder var screenView: some View {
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

/// The app's name beside the sidebar toggle in the title bar.
let wordmarkWidth: CGFloat = 44

/// The sidebar toggle and the app's name as the toolbar's leading item, without the shared glass plate.
struct SidebarToggleItem: ToolbarContent {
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
        ToolbarItem(placement: .navigation) {
            HStack(spacing: 12) {
                SidebarToggle()
                Text("Nook").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                    .fixedSize().frame(width: wordmarkWidth, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
            }
            // Clear of the traffic lights, as in the system's own sidebar apps.
            .padding(.leading, 12)
        }
    }
}

struct SidebarToggle: View {
    @Environment(UIState.self) var ui
    @State var hover = false

    var body: some View {
        Button { withAnimation(Motion.snappy) { ui.sidebarShown.toggle() } } label: {
            Image(systemName: "sidebar.leading").font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(hover ? Theme.ink : Theme.ink3)
                .frame(width: 28, height: 28)
                .background(hover ? Theme.subtle : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .onHover { hover = $0 }
        .keyboardShortcut("s", modifiers: [.command, .control])
        .help(ui.sidebarShown ? "Collapse sidebar" : "Expand sidebar")
        .accessibilityLabel("Sidebar")
        .accessibilityIdentifier("toolbar.sidebar")
    }
}

/// The title bar's band: the title, the screen's own controls (Inbox scope, Library kinds, Notes grouping), then the
/// quadrant readout and the ⌘K field at the trailing edge. On a full page: back to the list, and when it was edited.
struct TopBar: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @State var width: CGFloat = 0
    @State var backHover = false

    var body: some View {
        HStack(spacing: 16) {
            if let id = ui.page, let item = model.item(id) {
                backButton
                Spacer(minLength: 0)
                ItemActions(item: item)
                Text("Edited \(model.editedText(item))").font(.mono(11.5)).foregroundStyle(Theme.ink3).lineLimit(1)
                    .accessibilityIdentifier("page.edited")
            } else {
                title.layoutPriority(-1)
                accessory
                Spacer(minLength: 0)
                trailing
            }
            // ⌘K searches and jumps; capture is the bar at the foot (⌘N), and the panel on ⌘⇧Space.
            SearchField().frame(minWidth: 170, maxWidth: 280)
        }
        // Collapsed, the bar starts after the narrow rail: clear the traffic lights, the sidebar toggle and the name.
        .padding(.leading, ui.sidebarShown ? 20 : trafficLightsWidth + 12 + 28 + 12 + wordmarkWidth + 36 - railWidth - 1).padding(.trailing, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
        // Without it, VoiceOver reads every control as the screen title after the screen changes.
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder var accessory: some View {
        switch ui.screen {
        case .inbox: ScopeBar(inbox: model.snapshot.inbox)
        case .library: LibraryKindBar()
        case .notes: NotesGroupBar()
        default: EmptyView()
        }
    }

    @ViewBuilder var trailing: some View {
        switch ui.screen {
        // The quadrant readout only where it fits beside the scope and the ⌘K field.
        case .inbox where width > 820: LoadReadout(inbox: model.snapshot.inbox)
        case .notes: NewNoteButton()
        case .scratchpad: ScratchpadMoveButton()
        default: EmptyView()
        }
    }

    var backButton: some View {
        Button { ui.back() } label: {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left").font(.system(size: 11.5, weight: .semibold))
                Text(ui.screenTitle).font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(Theme.ink2)
            .padding(.leading, 6).padding(.trailing, 10).frame(height: 28)
            .background(backHover ? Theme.subtle : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .onHover { backHover = $0 }
        .help("Back (⌘[)")
        .accessibilityLabel("Back to \(ui.screenTitle)")
        .accessibilityIdentifier("page.back")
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

    /// The current list's items in screen order: what the peek steps through.
    func listIDs(_ model: NookModel) -> [String] {
        let s = model.snapshot
        switch screen {
        case .inbox:
            return (filter != .saved ? s.inbox.todo.map(\.id) : []) + (filter != .todo ? s.inbox.saved.map(\.id) : [])
        case .matrix: return Quadrant.allCases.flatMap { s.matrix[$0] ?? [] }.filter { !$0.isDone }.map(\.id)
        case .library: return s.library.filter { libraryKind == nil || $0.kind == libraryKind }.map(\.id)
        case .tag: return model.tagged(tag ?? "").map(\.id)
        case .notes: return s.notes.map(\.id)
        case .scratchpad: return []
        }
    }
}


/// "Search ⌘K" in the toolbar; opens the palette.
struct SearchField: View {
    @Environment(UIState.self) var ui
    @State var hover = false

    var body: some View {
        Button { ui.togglePalette() } label: {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium))
                Text("Search").font(.system(size: 12.5)).lineLimit(1)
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
        .buttonStyle(.plain).clickable()
        .onHover { h in withAnimation(Motion.snappy) { hover = h } }
        .accessibilityIdentifier("cmdk")
        .accessibilityLabel("Search")
    }
}

struct Sidebar: View {
    var rail = false
    let libraryKinds: [(Kind, String)] = [(.link, "Links"), (.image, "Images"), (.video, "Videos")]
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @State var tagsScrolled = false

    var body: some View {
        let s = model.snapshot
        VStack(alignment: .leading, spacing: 0) {
            // Fixed: the screens and the Library's kinds. Only the tags below scroll.
            VStack(alignment: .leading, spacing: 2) {
                NavRow(icon: "tray", title: "Inbox", count: s.inbox.openCount, active: ui.screen == .inbox, id: "nav.inbox") { go(.inbox) }
                NavRow(icon: "square.and.pencil", title: "Scratchpad", active: ui.screen == .scratchpad, id: "nav.scratchpad") { go(.scratchpad) }
                NavRow(icon: "checklist", title: "Tasks", count: model.openTasks, active: ui.screen == .matrix, id: "nav.matrix") { go(.matrix) }
                NavRow(icon: "doc.text", title: "Notes", count: s.notes.count, active: ui.screen == .notes, id: "nav.notes") { go(.notes) }
                NavRow(icon: "books.vertical", title: "Library", count: s.library.count, active: ui.screen == .library && ui.libraryKind == nil, id: "nav.library") {
                    go(.library); ui.libraryKind = nil
                }

                if rail { Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, 10).padding(.horizontal, 6) } else { GroupHeading("Library", count: s.library.count) }
                ForEach(libraryKinds, id: \.0) { kind, name in
                    NavRow(icon: Theme.symbol(kind), title: name, count: s.libraryCount(kind), small: true,
                           active: ui.screen == .library && ui.libraryKind == kind, id: "nav.library.\(kind.rawValue)") {
                        go(.library); ui.libraryKind = kind
                    }
                }
            }
            .padding(.horizontal, rail ? 8 : 10)
            .padding(.top, 4)

            // Tags take the place of folders. The rail has no room for their names.
            if !rail, !s.tags.isEmpty {
                GroupHeading("Tags", count: s.tags.count).padding(.horizontal, 10)
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(s.tags, id: \.name) { tag in
                            NavRow(icon: "number", title: tag.name, count: tag.count, small: true,
                                   active: ui.screen == .tag && ui.tag == tag.name, id: "nav.tag.\(tag.name)") {
                                ui.openTag(tag.name)
                            }
                        }
                    }
                    .padding(.horizontal, 10).padding(.bottom, 10)
                }
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 1 } action: { _, v in tagsScrolled = v }
                .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1).opacity(tagsScrolled ? 1 : 0) }
                .scrollIndicators(.automatic)
                .accessibilityIdentifier("sidebar.tags")
            } else {
                Spacer(minLength: 0)
            }
            StatusFooter(rail: rail)
        }
        .environment(\.sidebarRail, rail)
    }

    func go(_ screen: UIState.Screen) {
        guard ui.screen != screen || ui.page != nil else { return }
        withAnimation(Motion.snappy) {
            if ui.screen == screen { ui.page = nil } else { ui.screen = screen }
        }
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
                .buttonStyle(.plain).clickable()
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
                    .buttonStyle(.plain).clickable().font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.cobalt)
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
                .buttonStyle(.plain).clickable()
                .help("Sign in with Google to sync and turn on MCP")
                .accessibilityIdentifier("auth.prompt")
            } else {
                let offline = model.syncStatus == .offline
                Circle().fill(offline ? Theme.ink3 : Theme.live).frame(width: 6.5, height: 6.5)
                Text(host).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.ink2).lineLimit(1)
                Spacer(minLength: 0)
                SyncPill()
                Button { Task { await model.syncNow() } } label: {
                    Image(systemName: "arrow.triangle.2.circlepath").resizable().scaledToFit().fontWeight(.semibold)
                        .frame(width: 11, height: 11).foregroundStyle(Theme.ink3)
                        .frame(width: 18, height: 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain).clickable()
                .disabled(model.syncStatus == .syncing)
                .help("Sync now (⌘R)")
                .accessibilityLabel("Sync now")
                .accessibilityIdentifier("sync.now")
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
    var count: Int?
    init(_ text: String, count: Int? = nil) { self.text = text; self.count = count }
    var body: some View {
        HStack {
            Text(text.uppercased())
                .font(.system(size: 10.5, weight: .semibold)).tracking(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let count {
                Text("\(count)").font(.mono(11)).contentTransition(.numericText())
                    .accessibilityIdentifier("heading.\(text.lowercased()).count")
            }
        }
        .foregroundStyle(Theme.ink3)
        .padding(.horizontal, 10).padding(.top, 18).padding(.bottom, 6)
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
                    // One box per row size, so wide symbols (books, photo) match narrow ones (doc, #).
                    Image(systemName: icon).resizable().scaledToFit().fontWeight(active ? .semibold : .regular)
                        .frame(width: glyph, height: glyph)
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
        .buttonStyle(.plain).clickable()
        .onHover { hover = $0 }
        .help(rail ? (count.map { "\(title) (\($0))" } ?? title) : "")
        .accessibilityLabel(title)
        .accessibilityValue(count.map(String.init) ?? "")
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    var glyph: CGFloat { (rail ? 17 : small ? 14 : 16) - (icon == "number" ? 3 : 0) }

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
                        .buttonStyle(.plain).clickable()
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
