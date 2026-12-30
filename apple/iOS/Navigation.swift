import NookKit
import SwiftUI

/// A pushed item: a task opens its detail, a note its note screen, anything else its item screen.
/// `edit` opens a note straight into editing (a new note).
struct ItemRoute: Hashable {
    let id: String
    var edit = false
    /// Not an item: a tag's items, or the list of tags when empty.
    var tag: String? = nil

    static func tagged(_ tag: String) -> ItemRoute { ItemRoute(id: "", tag: tag) }
    static let tags = ItemRoute(id: "", tag: "")
}

/// One navigation path per tab, so a row, a mention chip, a timeline block or a search result pushes onto the tab
/// on screen. `RootTabs` owns it.
@MainActor @Observable
final class Router {
    var tab: PhoneTab = .inbox
    var paths: [PhoneTab: [ItemRoute]] = [:]

    func path(_ tab: PhoneTab) -> Binding<[ItemRoute]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    func open(_ id: String, edit: Bool = false) {
        paths[tab, default: []].append(ItemRoute(id: id, edit: edit))
    }

    /// Pushes everything tagged `tag` on the tab on screen.
    func openTag(_ tag: String) {
        paths[tab, default: []].append(.tagged(tag))
    }

    /// `nook://item/<id>`: pushes the item when it exists. Returns false for any other URL.
    func open(_ url: URL, model: NookModel) -> Bool {
        guard url.scheme == "nook" else { return false }
        if url.host() == "item", let id = url.pathComponents.last, model.item(id)?.deletedAt == nil { open(id) }
        return true
    }
}

extension View {
    func itemDetailDestination() -> some View {
        navigationDestination(for: ItemRoute.self) { route in ItemRouteScreen(route: route) }
    }
}

struct ItemRouteScreen: View {
    @Environment(NookModel.self) var model
    let route: ItemRoute

    var body: some View {
        if let tag = route.tag {
            if tag.isEmpty { TagsScreen() } else { TagScreen(tag: tag) }
        } else {
            itemScreen
        }
    }

    @ViewBuilder var itemScreen: some View {
        switch model.item(route.id)?.kind {
        case .task: TaskDetailScreen(id: route.id)
        case .note: NoteScreen(id: route.id, startEditing: route.edit)
        default: ItemDetailScreen(id: route.id)
        }
    }
}

/// Backlink cards that push the item they come from.
struct BacklinkList: View {
    @Environment(NookModel.self) var model
    @Environment(Router.self) var router
    let backlinks: [Item]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(backlinks) { from in
                Button { router.open(from.id) } label: {
                    BacklinkCard(title: from.mentionTitle, subtitle: model.backlinkSubtitle(from), kind: MentionKind(from), compact: true)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("backlink.\(from.mentionTitle)")
            }
        }
    }
}

/// An inline "Add a task" row: adds on Return and stays focused for the next one.
struct PhoneAddRow: View {
    let prompt: String
    let id: String
    let add: (String) -> Void
    @State var text = ""
    @FocusState var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).foregroundStyle(focused ? Theme.cobalt : Theme.ink3)
                .frame(width: 20)
            TextField(prompt, text: $text)
                .font(.system(size: 15.5))
                .foregroundStyle(Theme.ink)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit {
                    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty else { focused = false; return }
                    add(t)
                    text = ""
                    focused = true
                }
                .accessibilityIdentifier(id)
        }
        .listRowBackground(Theme.surface)
    }
}

/// Every kind at once, from the Inbox's magnifier. Picking a result pushes it, as a mention does.
struct SearchSheet: View {
    @Environment(NookModel.self) var model
    @Environment(Router.self) var router
    @Environment(\.dismiss) var dismiss
    @State var query = ""
    @FocusState var focused: Bool

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        let results = q.isEmpty ? [] : model.search(q)
        NavigationStack {
            List {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.ink3)
                    TextField("Tasks, notes, links, media", text: $query).font(.system(size: 16)).foregroundStyle(Theme.ink)
                        .focused($focused)
                        .submitLabel(.search)
                        .accessibilityIdentifier("search.field")
                }
                .padding(.horizontal, 12).frame(height: 38)
                .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .bareRow(top: 4, bottom: 2)
                ForEach(results) { item in
                    Button {
                        dismiss()
                        router.open(item.id)
                    } label: {
                        HStack(spacing: 12) {
                            if item.kind == .task {
                                QuadrantGlyph(quadrant: item.quadrant ?? .do, size: 17).frame(width: 34)
                            } else {
                                KindThumb(item: item)
                            }
                            PhoneRowText(title: item.title, sub: item.kind.rawValue.capitalized, done: item.isDone)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.surface)
                    .accessibilityIdentifier("search.\(item.title)")
                }
                if !q.isEmpty, results.isEmpty {
                    Text("Nothing matches “\(q)”.").font(.subheadline).foregroundStyle(Theme.ink3).listRowBackground(Theme.surface)
                }
            }
            .alcoveList()
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { focused = true }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.accessibilityIdentifier("search.close") } }
        }
        .tint(Theme.cobalt)
        .accessibilityIdentifier("search")
    }
}

// MARK: Tags

/// Every tag with how many items carry it, from the Notes and Library headers. Tags take the place of folders.
struct TagsScreen: View {
    @Environment(NookModel.self) var model

    var body: some View {
        let tags = model.snapshot.tags
        List {
            Section {
                ForEach(tags, id: \.name) { tag in
                    NavigationLink(value: ItemRoute.tagged(tag.name)) {
                        HStack(spacing: 12) {
                            Image(systemName: "number").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.cobalt)
                                .frame(width: 30, height: 30)
                                .background(Theme.cobaltTint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            Text(tag.name).font(.system(size: 15.5, weight: .medium)).foregroundStyle(Theme.ink)
                            Spacer()
                            Text("\(tag.count)").font(.mono(12.5)).foregroundStyle(Theme.ink3)
                        }
                    }
                    .listRowBackground(Theme.surface)
                    .accessibilityIdentifier("tags.\(tag.name)")
                }
                if tags.isEmpty {
                    Text("No tags yet. Type #word in a capture, or add tags in an item's detail.")
                        .font(.subheadline).foregroundStyle(Theme.ink3).listRowBackground(Theme.surface)
                }
            } header: {
                GroupLabel(title: "Tags", count: tags.count, id: "tags")
            }
        }
        .alcoveList()
        .navigationTitle("Tags")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .accessibilityIdentifier("tagsScreen")
    }
}

/// Everything tagged `tag`, newest edit first: tasks with their check, notes and saved items as on their tabs.
struct TagScreen: View {
    @Environment(NookModel.self) var model
    let tag: String

    var body: some View {
        let items = model.tagged(tag)
        List {
            Section {
                ForEach(items) { item in
                    if item.kind == .task {
                        PhoneTaskRow(item: item)
                    } else {
                        NavigationLink(value: ItemRoute(id: item.id)) {
                            if item.kind == .note {
                                NoteListRow(note: item)
                            } else {
                                HStack(spacing: 12) {
                                    KindThumb(item: item, width: 44, height: 42)
                                    PhoneRowText(title: item.title, sub: libraryMeta(item), agent: item.capturedByAgent)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .listRowBackground(Theme.surface)
                        .rowMenu(item)
                        .accessibilityIdentifier("tagged.\(item.title)")
                    }
                }
                if items.isEmpty {
                    Text("Nothing is tagged #\(tag) any more.").font(.subheadline).foregroundStyle(Theme.ink3).listRowBackground(Theme.surface)
                }
            } header: {
                GroupLabel(title: "#\(tag)", count: items.count, id: "tag")
            }
        }
        .alcoveList()
        .navigationTitle("#\(tag)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .accessibilityIdentifier("tagScreen")
    }
}

/// The round header button that opens the list of tags.
struct TagsButton: View {
    let id: String

    var body: some View {
        NavigationLink(value: ItemRoute.tags) {
            Image(systemName: "number").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.cobalt)
                .frame(width: 36, height: 36)
                .background(Theme.surface, in: Circle())
                .overlay(Circle().strokeBorder(Theme.line, lineWidth: 0.75))
                .frame(width: 44, height: 44).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tags")
        .accessibilityIdentifier(id)
    }
}
