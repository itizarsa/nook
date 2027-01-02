import NookKit
import SwiftUI

@main
struct NookiOSApp: App {
    @State var model = AppModel.shared
    @Environment(\.scenePhase) var scenePhase

    var body: some Scene {
        WindowGroup {
            RootTabs()
                .environment(model)
        }
        // Shares saved by the Share Extension while Nook was in the background.
        .onChange(of: scenePhase) { _, phase in if phase == .active { model.ingestCaptures() } }
    }
}

enum PhoneTab: String { case inbox, matrix, notes, library, scratchpad }

/// The app's one model, shared with App Intents: a Shortcut run while Nook is in the background (or that launches
/// it in the background) captures through the same model the screens show.
@MainActor
enum AppModel {
    #if DEBUG
    static let shared = NookModel.launch(seedIfEmpty: true)
    #else
    static let shared = NookModel.launch(seedIfEmpty: false)
    #endif
}

/// Toasts, shared by every tab.
@MainActor @Observable
final class Toaster {
    var message: String?
    /// The toast's Undo button, when it has one.
    var undo: (() -> Void)?
    @ObservationIgnored var task: Task<Void, Never>?

    func show(_ text: String, undo: (() -> Void)? = nil) {
        withAnimation(Motion.snappy) { message = text; self.undo = undo }
        task?.cancel()
        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(undo == nil ? 2.2 : 5))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.snappy) { self?.message = nil; self?.undo = nil }
        }
    }

    /// After a delete or Clear: a toast whose Undo restores what `model` deleted last.
    func showDeleted(_ text: String, model: NookModel) {
        show(text) { [weak self] in
            guard model.canUndoDelete else { return }
            model.undoDelete()
            self?.show("Restored")
        }
    }

    /// After a batch move out of the Inbox: a toast whose Undo puts every item back.
    func showFiled(_ text: String, model: NookModel) {
        show(text) { [weak self] in
            guard model.canUndoFile else { return }
            model.undoFile()
            self?.show("Back in Inbox")
        }
    }
}

struct RootTabs: View {
    @Environment(NookModel.self) var model
    @State var router = Router()
    @State var toaster = Toaster()
    @State var rowMenu = RowMenu()
    @State var scheme: ColorScheme?

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Inbox", systemImage: "tray", value: .inbox) { InboxScreen() }
                .badge(model.snapshot.inbox.doOpen)
            Tab("Scratchpad", systemImage: "square.and.pencil", value: .scratchpad) { ScratchpadTab() }
            Tab("Matrix", systemImage: "square.grid.2x2", value: .matrix) { MatrixTab() }
            Tab("Notes", systemImage: "doc.text", value: .notes) { NotesTab() }
            Tab("Library", systemImage: "books.vertical", value: .library) { LibraryTab() }
        }
        .tint(Theme.cobalt)
        .overlay { RowMenuOverlay() }
        .environment(toaster)
        .environment(rowMenu)
        .environment(router)
        // `nook://item/<id>` mention chips push the item on the tab on screen.
        .environment(\.openURL, OpenURLAction { url in router.open(url, model: model) ? .handled : .systemAction })
        .environment(\.openTag) { router.openTag($0) }
        .overlay(alignment: .top) {
            if let message = toaster.message {
                HStack(spacing: 12) {
                    Label(message, systemImage: "checkmark")
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(message)
                        .accessibilityIdentifier("toast")
                    if let undo = toaster.undo {
                        Button("Undo") { undo() }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.surface).fontWeight(.bold)
                            .frame(minHeight: 30).contentShape(Rectangle())
                            .accessibilityIdentifier("toast.undo")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.surface)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Theme.ink, in: Capsule())
                .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
                .accessibilityElement(children: .contain)
            }
        }
        .preferredColorScheme(scheme)
        .onAppear {
            #if DEBUG
            // Screenshots without input: `-nookTab matrix`, `-nookAppearance dark`.
            let d = UserDefaults.standard
            if let t = d.string(forKey: "nookTab").flatMap(PhoneTab.init(rawValue:)) { router.tab = t }
            if let a = d.string(forKey: "nookAppearance") { scheme = a == "dark" ? .dark : .light }
            // Every UI test starts with the day plan closed, whatever a previous run left.
            if d.bool(forKey: "uitest") { d.removeObject(forKey: "inboxTodayOpen") }
            #endif
        }
    }
}

/// The big title every tab opens with: a cobalt SF Mono eyebrow over a bold title, an optional trailing control.
struct PhoneHeader<Trailing: View>: View {
    let eyebrow: String
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(eyebrow.uppercased()).font(.mono(11.5, .semibold)).foregroundStyle(Theme.cobalt)
                Text(title).font(.system(size: 32, weight: .bold)).tracking(-0.5).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, 4)
    }
}

extension PhoneHeader where Trailing == EmptyView {
    init(eyebrow: String, title: String) { self.init(eyebrow: eyebrow, title: title) { EmptyView() } }
}

/// `TO DO · 5` in SF Mono over an inset group; the label and count are separate for tests.
struct GroupLabel: View {
    let title: String
    let count: Int?
    let id: String
    var color: Color = Theme.ink3

    var body: some View {
        HStack(spacing: 0) {
            Text(title.uppercased()).accessibilityLabel(title).accessibilityIdentifier("section.\(id)")
            if let count {
                Text(" · ").accessibilityHidden(true)
                Text("\(count)").accessibilityIdentifier("count.\(id)").contentTransition(.numericText())
            }
        }
        .font(.mono(11.5, .semibold))
        .foregroundStyle(color)
        .textCase(nil)
    }
}

/// Pull down on any list to sync now.
struct PullToSync: ViewModifier {
    @Environment(NookModel.self) var model
    func body(content: Content) -> some View {
        content.refreshable { await model.syncNow() }
    }
}

extension View {
    /// Inset grouped list on Alcove paper.
    func alcoveList() -> some View {
        listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .listSectionSpacing(14)
            .environment(\.defaultMinListRowHeight, 44)
            .modifier(PullToSync())
    }

    /// A header row that sits on the canvas, not in a card.
    func bareRow(top: CGFloat = 0, bottom: CGFloat = 0) -> some View {
        listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: top, leading: 4, bottom: bottom, trailing: 4))
            .listRowSeparator(.hidden)
    }
}

/// A rounded segmented control in Alcove's paper: the active segment lifts onto the surface.
struct Segmented<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value
    let id: (Value) -> String
    @Namespace var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, label in
                let on = selection == value
                Button { withAnimation(Motion.snappy) { selection = value } } label: {
                    Text(label).font(.system(size: 13, weight: on ? .semibold : .medium))
                        .foregroundStyle(on ? Theme.ink : Theme.ink2)
                        .frame(maxWidth: .infinity).frame(height: 30)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 7.5, style: .continuous).fill(Theme.surface)
                                    .shadow(color: .black.opacity(0.06), radius: 1.5, y: 1)
                                    .matchedGeometryEffect(id: "seg", in: ns)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier(id(value))
            }
        }
        .padding(3)
        .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
