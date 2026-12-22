import AuthenticationServices
import NookKit
import SwiftUI

struct RootView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        VStack(spacing: 0) {
            TitleBar()
            GeometryReader { geo in
                let narrow = geo.size.width < 1180
                HStack(alignment: .top, spacing: 10) {
                    Sidebar().frame(width: narrow ? 200 : 232)
                    Panel { mainView }
                    if ui.screen == .inbox {
                        Panel {
                            if let id = ui.selection, let item = model.item(id) {
                                DetailPanel(item: item)
                            } else {
                                TodayPanel()
                            }
                        }
                        .frame(width: narrow ? 320 : 360)
                    }
                }
                .padding([.horizontal, .bottom], 10)
            }
        }
        .background(Theme.ground)
        .ignoresSafeArea()
        .preferredColorScheme(.light)
        .environment(\.openURL, OpenURLAction { ui.open($0, model: model) })
        .overlay { if ui.paletteOpen { Palette() } }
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

/// A floating white panel on the graphite ground.
struct Panel<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.18), radius: 0.5, y: 1)
            .shadow(color: .black.opacity(0.45), radius: 12, y: 8)
    }
}

struct TitleBar: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.webAuthenticationSession) var webAuthenticationSession
    @State var hover = false

    var body: some View {
        ZStack {
            Button { ui.paletteOpen = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 13))
                    Text("Search, or capture anything").font(.system(size: 13))
                    Spacer()
                    Text("⌘K").font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.railLine))
                }
                .foregroundStyle(Theme.chromeDim)
                .padding(.horizontal, 12)
                .frame(maxWidth: 520, minHeight: 34)
                .background(hover ? Theme.chromeActive : Theme.rail2, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(hover ? Color(hex: 0x3A3A41) : Theme.railLine))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hover = $0 }
            .accessibilityIdentifier("cmdk")
            .accessibilityLabel("Search, or capture anything")
            .padding(.horizontal, 200)

            HStack {
                Spacer()
                if !model.connected && model.signingIn {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.mini).tint(Theme.chromeDim)
                        Text("Finish signing in in your browser").font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.chromeDim)
                        Button("Cancel") { BrowserSignIn.shared.cancel() }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.chromeText)
                            .accessibilityIdentifier("auth.cancel")
                    }
                    .padding(.horizontal, 10).frame(height: 24)
                    .overlay(Capsule().stroke(Theme.railLine))
                } else if !model.connected {
                    Button {
                        Task { await model.signIn(with: webAuthenticationSession) }
                    } label: {
                        HStack(spacing: 6) {
                            Circle().fill(Theme.chromeFaint).frame(width: 7, height: 7)
                            Text("Sign in to sync").font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(Theme.chromeDim)
                        .padding(.horizontal, 10).frame(height: 24)
                        .overlay(Capsule().stroke(Theme.railLine))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Sign in with Google to sync and turn on MCP")
                    .accessibilityIdentifier("auth.prompt")
                } else {
                    HStack(spacing: 6) {
                        Circle().fill(model.syncStatus == .offline ? Theme.chromeFaint : Theme.live).frame(width: 7, height: 7)
                        Text("MCP on").font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(Theme.chromeDim)
                    .padding(.horizontal, 10).frame(height: 24)
                    .overlay(Capsule().stroke(Theme.railLine))
                    .help(model.serverURL + "/mcp")
                    .accessibilityIdentifier("mcp-status")
                }
            }
            .padding(.trailing, 14)
        }
        .frame(height: 52)
    }
}

struct Sidebar: View {
    let libraryKinds: [(Kind, String)] = [(.link, "Links"), (.image, "Images"), (.video, "Videos"), (.text, "Text")]
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        let s = model.snapshot
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                NavRow(icon: "tray", title: "Inbox", count: s.inbox.openCount, active: ui.screen == .inbox, id: "nav.inbox") { ui.screen = .inbox }
                NavRow(icon: "calendar", title: "Today", active: ui.screen == .today, id: "nav.today") { ui.screen = .today }
                NavRow(icon: "square.grid.2x2", title: "Matrix", active: ui.screen == .matrix, id: "nav.matrix") { ui.screen = .matrix }
                NavRow(icon: "doc.text", title: "Notes", active: ui.screen == .notes, id: "nav.notes") { ui.screen = .notes }
                NavRow(icon: "books.vertical", title: "Library", active: ui.screen == .library && ui.libraryKind == nil, id: "nav.library") {
                    ui.screen = .library; ui.libraryKind = nil
                }

                GroupHeading("Quadrants")
                ForEach(Quadrant.allCases, id: \.self) { q in
                    NavRow(ring: Theme.qBase(q), title: q.name, count: s.openCount(q), active: false, id: "nav.quadrant.\(q.rawValue)") { ui.screen = .matrix }
                }

                GroupHeading("Library")
                ForEach(libraryKinds, id: \.0) { kind, name in
                    NavRow(icon: Theme.symbol(kind), title: name, count: s.libraryCount(kind),
                           active: ui.screen == .library && ui.libraryKind == kind, id: "nav.library.\(kind.rawValue)") {
                        ui.screen = .library; ui.libraryKind = kind
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)
        }
        .scrollIndicators(.never)
    }
}

struct GroupHeading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11.5, weight: .semibold)).tracking(0.25)
            .foregroundStyle(Theme.chromeFaint)
            .padding(.horizontal, 10).padding(.top, 22).padding(.bottom, 6)
    }
}

struct NavRow: View {
    var icon: String? = nil
    var ring: Color? = nil
    let title: String
    var count: Int? = nil
    let active: Bool
    let id: String
    let action: () -> Void
    @State var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 13)).frame(width: 16)
                } else if let ring {
                    Circle().strokeBorder(ring, lineWidth: 2).frame(width: 12, height: 12).frame(width: 16)
                }
                Text(title).font(.system(size: 13.5, weight: .medium))
                Spacer()
                if let count {
                    Text("\(count)").font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.chromeFaint)
                }
            }
            .foregroundStyle(active ? Theme.panel : Theme.chromeText)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(active ? Theme.chromeActive : (hover ? Color.white.opacity(0.04) : .clear), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel(title)
        .accessibilityValue(count.map(String.init) ?? "")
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
            .foregroundStyle(.white)
            .padding(.horizontal, 14).frame(height: 38)
            .background(Theme.ink, in: Capsule())
            .shadow(color: .black.opacity(0.5), radius: 15, y: 10)
            .padding(.bottom, 26)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityIdentifier("toast")
        }
    }
}
