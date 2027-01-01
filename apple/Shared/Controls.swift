import ImageIO
import NookKit
import SwiftUI

/// A block's length: 15, 30, 45, 60, 90 or 120 minutes, as a menu. Used by the Mac schedule row and the
/// block editor; the iPhone task detail takes it as is:
/// `DurationPicker(minutes: b.endMin - b.startMin) { model.schedule(task.id, at: startDate(b), minutes: $0) }`.
struct DurationPicker: View {
    let minutes: Int
    let set: (Int) -> Void

    static let choices = [15, 30, 45, 60, 90, 120]

    var body: some View {
        let options = Self.choices.contains(minutes) ? Self.choices : (Self.choices + [minutes]).sorted()
        Picker("Length", selection: Binding(get: { minutes }, set: { if $0 != minutes { set($0) } })) {
            ForEach(options, id: \.self) { Text(Self.label($0)).tag($0) }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
        .accessibilityLabel("Length")
        .accessibilityValue(Self.label(minutes))
        .accessibilityIdentifier("duration")
    }

    /// "15 min", "1 h", "1 h 30".
    static func label(_ m: Int) -> String {
        m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60)"
    }
}

/// An item's `#tags` as removable chips, then a field that adds more (space or comma separated) on ↵.
struct TagEditor: View {
    @Environment(NookModel.self) var model
    @Environment(\.openTag) var openTag
    let item: Item
    var size: CGFloat = 11.5
    @State var text = ""

    var body: some View {
        FlowLayout(spacing: 6, lineSpacing: 6) {
            ForEach(item.tags, id: \.self) { tag in
                HStack(spacing: 4) {
                    // Where the app can show a tag's items, the name opens them and the × removes the tag.
                    if let openTag {
                        Button { openTag(tag) } label: { Text("#\(tag)").contentShape(Rectangle()) }
                            .buttonStyle(.plain).clickable()
                            .accessibilityLabel("Show #\(tag)")
                            .accessibilityIdentifier("tagchip.\(tag)")
                        remove(tag) { Image(systemName: "xmark").font(.system(size: size * 0.7, weight: .bold)) }
                    } else {
                        remove(tag) {
                            HStack(spacing: 4) {
                                Text("#\(tag)")
                                Image(systemName: "xmark").font(.system(size: size * 0.7, weight: .bold))
                            }
                        }
                    }
                }
                .font(.system(size: size, weight: .medium)).foregroundStyle(Theme.ink3)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 5))
            }
            TextField("Add tag", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: size))
                .frame(width: size * 8)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                #endif
                .onSubmit(add)
                .accessibilityIdentifier("tags.add")
        }
    }

    func remove<Label: View>(_ tag: String, @ViewBuilder label: () -> Label) -> some View {
        Button { model.setTags(item.id, item.tags.filter { $0 != tag }) } label: { label().contentShape(Rectangle()) }
            .buttonStyle(.plain).clickable()
            .accessibilityLabel("Remove tag \(tag)")
            .accessibilityIdentifier("tag.\(tag)")
    }

    func add() {
        let new = text.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        text = ""
        guard !new.isEmpty else { return }
        model.setTags(item.id, item.tags + new)
    }
}

/// Previous / next week and a Today reset, above a week strip.
struct WeekNav: View {
    @Environment(NookModel.self) var model
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    var size: CGFloat = 12.5

    var body: some View {
        let onToday = Calendar.current.isDate(model.selectedDate, inSameDayAs: Clock.now)
        HStack(spacing: 2) {
            Text((model.weekDates.first ?? model.selectedDate).formatted(.dateTime.month(.wide).year()))
                .font(.system(size: size, weight: .semibold)).foregroundStyle(Theme.ink2)
                .accessibilityIdentifier("week.month")
            Spacer(minLength: 4)
            if !onToday {
                Button("Today") { go { model.goToToday(Clock.now) } }
                    .buttonStyle(.plain).clickable()
                    .font(.system(size: size, weight: .semibold)).foregroundStyle(Theme.cobalt)
                    .padding(.horizontal, 6)
                    .accessibilityIdentifier("week.today")
            }
            arrow("chevron.left", "Previous week", "week.prev") { model.shiftWeek(-1) }
            arrow("chevron.right", "Next week", "week.next") { model.shiftWeek(1) }
        }
    }

    func arrow(_ icon: String, _ label: String, _ id: String, _ action: @escaping () -> Void) -> some View {
        Button { go(action) } label: {
            Image(systemName: icon).font(.system(size: size * 0.9, weight: .semibold)).foregroundStyle(Theme.ink3)
                #if os(iOS)
                .frame(width: 36, height: 32)
                #else
                .frame(width: 22, height: 22)
                #endif
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .help(label)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    func go(_ action: () -> Void) { withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { action() } }
}

/// Sync trouble or work in flight, as a small pill: signed out, failed, offline, N pending. Nothing when all is
/// synced or sync is off.
struct SyncPill: View {
    @Environment(NookModel.self) var model

    var body: some View {
        if let (text, icon, color, help) = state {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
                Text(text).font(.mono(10.5, .semibold)).lineLimit(1)
            }
            .foregroundStyle(color)
            .padding(.horizontal, 6).padding(.vertical, 2.5)
            .background(color.opacity(0.12), in: Capsule())
            .help(help)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .accessibilityIdentifier("sync.status")
        }
    }

    var state: (String, String, Color, String)? {
        let n = model.snapshot.pending
        switch model.syncStatus {
        case .off: return nil
        case .signedOut: return ("Signed out", "person.crop.circle.badge.exclamationmark", Theme.q(.delegate), "Sign in again to sync")
        case .failed(let message): return ("Sync failed", "exclamationmark.triangle", Theme.q(.do), message)
        case .offline: return (n > 0 ? "Offline · \(n)" : "Offline", "wifi.slash", Theme.ink3, "Can't reach the server; \(counted(n, "change")) waiting")
        case .syncing where n > 0: return ("Syncing \(n)", "arrow.triangle.2.circlepath", Theme.cobalt, "Sending \(counted(n, "change"))")
        case .idle where n > 0: return ("\(n) pending", "clock", Theme.ink3, "\(counted(n, "change")) waiting to sync")
        default: return nil
        }
    }
}

/// A block's popover: rename it (title-only blocks), change its length, or delete it.
struct BlockEditor: View {
    @Environment(NookModel.self) var model
    @Environment(\.dismiss) var dismiss
    let block: Block
    @State var title = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(hourText(block.startMin))–\(hourText(block.endMin))").font(.mono(11.5, .medium)).foregroundStyle(Theme.ink3)
            if block.itemId == nil {
                TextField("Block", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { save(); dismiss() }
                    .accessibilityIdentifier("block.edit.title")
            } else {
                Text(block.title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Theme.ink).lineLimit(2)
            }
            HStack {
                Text("Length").font(.system(size: 13)).foregroundStyle(Theme.ink2)
                Spacer()
                DurationPicker(minutes: block.endMin - block.startMin) { model.editBlock(block.id, minutes: $0) }
            }
            Button(role: .destructive) {
                model.deleteBlock(block.id)
                dismiss()
            } label: {
                Label("Delete block", systemImage: "trash").font(.system(size: 13, weight: .medium))
            }
            .buttonStyle(.plain).clickable()
            .foregroundStyle(Theme.q(.do))
            .accessibilityIdentifier("block.edit.delete")
        }
        .padding(14)
        .frame(width: 240)
        // A new block's placeholder title is left for the prompt, so typing replaces it.
        .onAppear { title = block.title == "Block" ? "" : block.title }
        .onDisappear(perform: save)
    }

    func save() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty, t != block.title { model.editBlock(block.id, title: t) }
    }
}

// MARK: Media thumbnails

/// An image item's picture, downsampled and cached; `placeholder` until it loads, or when it can't.
struct MediaThumb<Placeholder: View>: View {
    @Environment(NookModel.self) private var model: NookModel?
    @Environment(\.displayScale) private var scale
    let item: Item
    var maxSide: CGFloat = 240
    @ViewBuilder var placeholder: Placeholder
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                placeholder
            }
        }
        .task(id: item.id) {
            let pixels = Int(maxSide * scale)
            if let hit = ThumbnailCache.shared.cached(item.id, pixels) { image = hit; return }
            guard item.kind == .image, let model, let url = await model.mediaFile(for: item) else { return }
            image = await ThumbnailCache.shared.load(url, key: item.id, pixels: pixels)
        }
    }
}

/// Downsampled thumbnails kept in memory, by item and size.
final class ThumbnailCache: @unchecked Sendable {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, CGImage>()

    init() { cache.countLimit = 300 }

    func cached(_ key: String, _ pixels: Int) -> CGImage? { cache.object(forKey: "\(key)@\(pixels)" as NSString) }

    func load(_ url: URL, key: String, pixels: Int) async -> CGImage? {
        let image = await Task.detached(priority: .utility) { Self.downsample(url, pixels: pixels) }.value
        if let image { cache.setObject(image, forKey: "\(key)@\(pixels)" as NSString) }
        return image
    }

    /// ImageIO's thumbnail path: decodes only what the size needs, oriented.
    static func downsample(_ url: URL, pixels: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(pixels, 32),
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }
}
