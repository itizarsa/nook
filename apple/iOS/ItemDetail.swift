import AVKit
import NookKit
import SafariServices
import SwiftUI

/// A pushed Library or Saved item.
struct ItemRoute: Hashable { let id: String }

extension View {
    func itemDetailDestination() -> some View {
        navigationDestination(for: ItemRoute.self) { ItemDetailScreen(id: $0.id) }
    }
}

/// A link, image, video or text item: what it holds, its note, tags and backlinks, as the Mac detail panel shows,
/// plus edit, share, move out of the Inbox and delete.
struct ItemDetailScreen: View {
    @Environment(NookModel.self) var model
    @Environment(Toaster.self) var toaster
    @Environment(\.dismiss) var dismiss
    let id: String

    @State var editing = false
    @State var editingURL = false
    @State var newURL = ""
    @State var safari: SafariURL?
    @State var file: URL?
    @State var image: UIImage?
    @State var player: AVPlayer?
    @State var loaded = false
    @State var viewer = false

    var body: some View {
        // Reading the snapshot re-renders this screen after every write or sync.
        let _ = model.snapshot.library
        if let item = model.item(id), item.deletedAt == nil {
            content(item)
        } else {
            ContentUnavailableView("Deleted", systemImage: "trash").background(Theme.canvas)
        }
    }

    func content(_ item: Item) -> some View {
        let backlinks = model.backlinks(item.id)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if item.kind == .image || item.kind == .video { media(item) }
                VStack(alignment: .leading, spacing: 6) {
                    Text(libraryMeta(item).uppercased()).font(.mono(11, .semibold)).foregroundStyle(Theme.ink3).lineLimit(1)
                    Text(item.title).font(.system(size: 24, weight: .bold)).tracking(-0.4).foregroundStyle(Theme.ink)
                        .textSelection(.enabled)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("detail.title")
                }
                if item.kind == .link, let url = item.url { linkActions(item, url) }
                if item.kind == .text {
                    Text(item.body).font(.system(size: 16)).foregroundStyle(Theme.ink).lineSpacing(5)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityIdentifier("detail.text")
                } else if !item.body.isEmpty {
                    Text(mentionText(item.body)).font(.system(size: 15)).foregroundStyle(Theme.ink2).lineSpacing(4)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("detail.note")
                }
                TagEditor(item: item, size: 13)
                if item.inboxAt != nil {
                    Button { model.file(item.id); toaster.show("Moved out of Inbox") } label: {
                        Label("Move out of Inbox", systemImage: "tray.and.arrow.up")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.ink2)
                            .padding(.horizontal, 14).frame(height: 36)
                            .background(Theme.subtle, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("detail.file")
                }
                if !backlinks.isEmpty {
                    Rectangle().fill(Theme.line).frame(height: 1).padding(.top, 4)
                    GroupLabel(title: "Mentioned in", count: backlinks.count, id: "detail.backlinks")
                    VStack(spacing: 8) {
                        ForEach(backlinks) { from in
                            BacklinkCard(title: from.mentionTitle, subtitle: model.backlinkSubtitle(from), kind: MentionKind(from), compact: true, id: from.id)
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.surface)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let share = shareItem(item) { share }
                Menu {
                    Button("Edit", systemImage: "pencil") { editing = true }
                    if let kind = item.moveKind {
                        Button(moveLabel(kind), systemImage: kind == .note ? "doc.text" : "books.vertical") {
                            dismiss()
                            model.move(item.id, to: kind)
                            toaster.show(kind == .note ? "Moved to Notes" : "Moved to Library")
                        }
                    }
                    if item.inboxAt != nil {
                        Button("Move out of Inbox", systemImage: "tray.and.arrow.up") { model.file(item.id); toaster.show("Moved out of Inbox") }
                    }
                    if item.kind == .link {
                        Button("Edit URL", systemImage: "link") { newURL = item.url ?? ""; editingURL = true }
                        Button("Refresh Preview", systemImage: "arrow.clockwise") { model.refreshPreview(item.id); toaster.show("Refreshing preview") }
                    }
                    // No confirmation: the toast's Undo brings it back.
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        dismiss()
                        model.delete(item.id)
                        toaster.showDeleted("Deleted", model: model)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("More")
                .accessibilityIdentifier("detail.more")
            }
        }
        .alert("Edit URL", isPresented: $editingURL) {
            TextField("https://", text: $newURL)
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityIdentifier("detail.url.field")
            Button("Cancel", role: .cancel) {}
            Button("Save") { model.setURL(item.id, newURL); toaster.show("Link updated") }
                .accessibilityIdentifier("detail.url.save")
        }
        .sheet(isPresented: $editing) { EditItemSheet(item: item).environment(model) }
        .fullScreenCover(item: $safari) { SafariView(url: $0.url).ignoresSafeArea() }
        .fullScreenCover(isPresented: $viewer) { if let image { ImageViewer(image: image) } }
        .task(id: item.meta["mediaKey"]?.stringValue) { await loadMedia(item) }
        .accessibilityIdentifier("detail")
    }

    // MARK: Link

    func linkActions(_ item: Item, _ url: String) -> some View {
        let link = URL(string: url)
        return VStack(alignment: .leading, spacing: 12) {
            LinkPreview(item: item)
            Label(item.meta["siteName"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? link?.host() ?? url, systemImage: "link")
                .font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.cobalt).lineLimit(1)
                .accessibilityIdentifier("detail.site")
            HStack(spacing: 8) {
                Button { open(link) } label: {
                    Label("Open", systemImage: "safari").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 18).frame(height: 40)
                        .background(Theme.cobalt, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(link == nil)
                .accessibilityIdentifier("detail.open")
                if let link {
                    ShareLink(item: link) {
                        Label("Share", systemImage: "square.and.arrow.up").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink2)
                            .padding(.horizontal, 16).frame(height: 40)
                            .background(Theme.subtle, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @Environment(\.openURL) var openURL

    func open(_ url: URL?) {
        guard let url else { return }
        if ["http", "https"].contains(url.scheme?.lowercased()) { safari = SafariURL(url: url) } else { openURL(url) }
    }

    // MARK: Media

    @ViewBuilder func media(_ item: Item) -> some View {
        let ratio = mediaRatio(item)
        Group {
            if item.kind == .image, let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { viewer = true }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("Open image")
                    .accessibilityIdentifier("detail.image")
            } else if item.kind == .video, let player {
                VideoPlayer(player: player).aspectRatio(ratio ?? 16 / 9, contentMode: .fit)
                    .accessibilityIdentifier("detail.video")
            } else {
                ZStack {
                    if item.kind == .image { WhiteboardThumb() } else { VideoThumb() }
                    if !loaded {
                        ProgressView().tint(Theme.ink2)
                    } else {
                        Text("Not downloaded yet").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink3)
                            .padding(.horizontal, 10).padding(.vertical, 5).background(Theme.surface, in: Capsule())
                            .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 12)
                    }
                }
                .aspectRatio(ratio ?? 4 / 3, contentMode: .fit)
                .accessibilityIdentifier("detail.media.placeholder")
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.75))
    }

    func mediaRatio(_ item: Item) -> CGFloat? {
        guard let w = item.meta["width"]?.numberValue, let h = item.meta["height"]?.numberValue, w > 0, h > 0 else { return nil }
        return w / h
    }

    func loadMedia(_ item: Item) async {
        guard item.kind == .image || item.kind == .video else { loaded = true; return }
        defer { loaded = true }
        guard let src = await model.mediaFile(for: item) else { return }
        let typed = typedMediaFile(src, mime: item.meta["mime"]?.stringValue, title: item.title)
        file = typed
        if item.kind == .image {
            image = await Task.detached { UIImage(contentsOfFile: typed.path) }.value
        } else {
            player = AVPlayer(url: typed)
        }
    }

    // MARK: Share

    /// The toolbar share button. Links have theirs beside Open.
    func shareItem(_ item: Item) -> AnyView? {
        switch item.kind {
        case .text:
            return AnyView(ShareLink(item: item.body) { Image(systemName: "square.and.arrow.up") }.accessibilityIdentifier("detail.share"))
        case .image, .video:
            guard let file else { return nil }
            return AnyView(ShareLink(item: file) { Image(systemName: "square.and.arrow.up") }.accessibilityIdentifier("detail.share"))
        default:
            return nil
        }
    }
}

struct SafariURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.preferredControlTintColor = UIColor(Theme.cobalt)
        return vc
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

// MARK: Edit

struct EditItemSheet: View {
    @Environment(NookModel.self) var model
    @Environment(\.dismiss) var dismiss
    let item: Item
    @State var title = ""
    @State var note = ""
    @State var tags = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Title") {
                    TextField("Title", text: $title, axis: .vertical).lineLimit(1...4)
                        .accessibilityIdentifier("detail.edit.title")
                }
                Section(item.kind == .text ? "Text" : "Note") {
                    TextField(item.kind == .text ? "Text" : "Add a note", text: $note, axis: .vertical).lineLimit(3...14)
                        .accessibilityIdentifier("detail.edit.note")
                }
                .listRowBackground(Theme.surface)
                Section("Tags") {
                    TextField("#work #home", text: $tags)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("detail.edit.tags")
                }
                .listRowBackground(Theme.surface)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .navigationTitle("Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.edit(item.id, title: title, body: note.trimmingCharacters(in: .whitespacesAndNewlines))
                        model.setTags(item.id, tags.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init))
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("detail.edit.save")
                }
            }
        }
        .tint(Theme.cobalt)
        .onAppear { title = item.title; note = item.body; tags = item.tags.map { "#\($0)" }.joined(separator: " ") }
    }
}

// MARK: Image viewer

/// Full screen on black, pinch or double-tap to zoom, swipe the close button away.
struct ImageViewer: View {
    @Environment(\.dismiss) var dismiss
    let image: UIImage

    var body: some View {
        ZoomableImage(image: image)
            .ignoresSafeArea()
            .background(Color.black.ignoresSafeArea())
            .overlay(alignment: .topTrailing) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 36, height: 36).background(.ultraThinMaterial, in: Circle())
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Close")
                .accessibilityIdentifier("viewer.close")
                .padding(.trailing, 12)
            }
            .statusBarHidden()
    }
}

struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 6
        scroll.delegate = context.coordinator
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.backgroundColor = .black
        let view = UIImageView(image: image)
        view.contentMode = .scaleAspectFit
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.addSubview(view)
        context.coordinator.view = view
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTap(_:)))
        tap.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(tap)
        return scroll
    }

    func updateUIView(_ scroll: UIScrollView, context: Context) {
        if scroll.zoomScale == 1 { context.coordinator.view?.frame = scroll.bounds }
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var view: UIImageView?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { view }

        @objc func doubleTap(_ g: UITapGestureRecognizer) {
            guard let scroll = g.view as? UIScrollView, let view else { return }
            if scroll.zoomScale > 1 {
                scroll.setZoomScale(1, animated: true)
            } else {
                let p = g.location(in: view)
                let size = CGSize(width: scroll.bounds.width / 3, height: scroll.bounds.height / 3)
                scroll.zoom(to: CGRect(x: p.x - size.width / 2, y: p.y - size.height / 2, width: size.width, height: size.height), animated: true)
            }
        }
    }
}
