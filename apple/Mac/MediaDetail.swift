import AVKit
import NookKit
import QuickLook
import SwiftUI

/// An image or video beside its details, which stay put however tall the picture is: title, size, tags, note, and the
/// text in the image. A tall picture fits the pane's width and scrolls; any other fits whole. Without room for both,
/// the details go above and the picture takes at most 60% of the height.
struct MediaDetail: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item
    let size: CGSize
    /// The window has room for the details column.
    let wide: Bool

    @State var file: URL?
    @State var image: NSImage?
    @State var player: AVPlayer?
    @State var loaded = false
    @State var preview: URL?

    static let column: CGFloat = 320
    static let inset: CGFloat = 24

    var body: some View {
        Group {
            if wide {
                HStack(spacing: 0) {
                    pane
                    Rectangle().fill(Theme.line).frame(width: 1)
                    ScrollView { details.padding(.horizontal, 20).padding(.vertical, 22) }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(width: Self.column)
                }
                .frame(height: size.height)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        details.padding(.horizontal, 28).padding(.vertical, 22)
                        pane.frame(height: min(size.height * 0.6, Self.height(ratio, width: size.width)))
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: size.height)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("detail-panel")
        .quickLookPreview($preview)
        .task(id: item.id) { await load() }
        .onChange(of: ui.quickLook) { preview = file }
    }

    var ratio: CGFloat { item.mediaRatio ?? image.map { $0.size.width / max($0.size.height, 1) } ?? 4 / 3 }

    /// A picture this tall for its width is unreadable when it fits whole.
    static func isTall(_ ratio: CGFloat) -> Bool { ratio < 1 / 1.6 }

    /// The pane's height with the whole picture in it.
    static func height(_ ratio: CGFloat, width: CGFloat) -> CGFloat { (width - 2 * inset) / ratio + 2 * inset }

    /// The peek's height: as tall as the picture needs at the pane's width, and all there is for a tall one.
    static func peekHeight(_ item: Item, width: CGFloat, max limit: CGFloat, wide: Bool) -> CGFloat {
        guard wide, let ratio = item.mediaRatio else { return limit }
        return min(limit, max(height(ratio, width: width - column - 1), 440))
    }

    // MARK: Picture

    var pane: some View {
        Group {
            if item.kind == .image, let image {
                Group {
                    if Self.isTall(ratio) {
                        ScrollView { picture(image).padding(Self.inset) }
                    } else {
                        picture(image).padding(Self.inset).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .overlay(alignment: .bottomLeading) { fullSize.padding(Self.inset + 10) }
            } else if item.kind == .video, let player {
                VideoPlayer(player: player).aspectRatio(ratio, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(Self.inset).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("detail.video")
            } else {
                VStack(spacing: 10) {
                    if loaded {
                        Image(systemName: Theme.symbol(item.kind)).font(.system(size: 22)).foregroundStyle(Theme.ink3)
                        Text("Not downloaded yet").font(.system(size: 12.5)).foregroundStyle(Theme.ink3)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("detail.media.placeholder")
            }
        }
        .background(Theme.canvas)
    }

    func picture(_ image: NSImage) -> some View {
        Image(nsImage: image).resizable().scaledToFit()
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
            .clickable()
            .onTapGesture { preview = file }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Open image")
            .accessibilityIdentifier("detail.image")
    }

    var fullSize: some View {
        Button { preview = file } label: {
            Label("View full size", systemImage: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink)
                .padding(.horizontal, 11).frame(height: 28)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.strongLine, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .help("View full size (Space)")
        .accessibilityIdentifier("detail.fullsize")
    }

    // MARK: Details

    var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            EditableTitle(item: item, size: 18).id(item.id).accessibilityIdentifier("detail.title")
            HStack(spacing: 14) {
                Text(item.kind.rawValue.capitalized).font(.system(size: 12.5))
                if let dimensions = item.dimensions { Text(dimensions).font(.mono(12)) }
            }
            .foregroundStyle(Theme.ink3)
            .padding(.top, 6)
            field("Tags") { SuggestedTags(item: item) }
            field("Note") { ItemNote(item: item) }
            if let text = item.meta["text"]?.stringValue, !text.isEmpty {
                field("Text in image") {
                    Text(text).font(.system(size: 12.5)).foregroundStyle(Theme.ink2).lineSpacing(4)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("detail.source.text")
                    Button("Copy text") { copyToPasteboard(text, ui: ui) }
                        .buttonStyle(.plain).clickable()
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.cobalt)
                        .accessibilityIdentifier("detail.source.copy")
                }
            }
            Backlinks(item: item)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The column is too narrow for labels at the side.
    func field<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label).font(.system(size: 12.5)).foregroundStyle(Theme.ink3)
            content()
        }
        .padding(.top, 20)
    }

    func load() async {
        file = nil; image = nil; player = nil; loaded = false
        defer { loaded = true }
        guard let src = await model.mediaFile(for: item) else { return }
        let typed = typedMediaFile(src, mime: item.meta["mime"]?.stringValue, title: item.title)
        file = typed
        if item.kind == .image {
            // Read off the main actor; NSImage is built here since older SDKs don't mark it Sendable.
            let data = await Task.detached { try? Data(contentsOf: typed) }.value
            image = data.flatMap(NSImage.init(data:))
        } else {
            player = AVPlayer(url: typed)
        }
    }
}
