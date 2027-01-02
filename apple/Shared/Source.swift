import NookKit
import SwiftUI

/// Where an item came from, and its note: the second line of Mac rows, iPhone rows and Library cards (`RowMeta`).
struct SourceLine: View {
    @Environment(NookModel.self) private var model: NookModel?
    let item: Item
    var size: CGFloat = 12
    /// Library cards show only the source.
    var showsNote = true

    var body: some View {
        let meta = RowMeta(item, fetching: model?.isFetching == true)
        HStack(spacing: size) {
            HStack(spacing: size * 0.5) {
                if item.capturedByAgent { Circle().fill(Theme.live).frame(width: 5.5, height: 5.5).accessibilityLabel("From an agent") }
                SourceMark(item: item, source: meta.source, size: size + 2)
                Text(meta.label).foregroundStyle(Theme.ink3).lineLimit(1)
            }
            .layoutPriority(1)
            if showsNote, let note = meta.note {
                HStack(spacing: size * 0.4) {
                    // A note's or a text entry's own words aren't a note on it.
                    if !item.isNoteLike { Image(systemName: "pencil").font(.system(size: size - 1)).accessibilityLabel("Note") }
                    Text(plainText(note)).lineLimit(1)
                }
                .foregroundStyle(Theme.ink2)
            }
        }
        .font(.system(size: size))
    }
}

/// The small mark before a source: the site's favicon, X's mark, the kind's symbol, or a spinner while details load.
struct SourceMark: View {
    let item: Item
    let source: RowMeta.Source
    var size: CGFloat = 14

    var body: some View {
        Group {
            switch source {
            case .site: Favicon(url: item.url.flatMap(URL.init(string:)), size: size)
            case .post: XMark(size: size)
            case .kind(let kind): Image(systemName: Theme.symbol(kind)).font(.system(size: size * 0.82)).foregroundStyle(Theme.ink3)
            case .fetching: ProgressView().controlSize(.mini).scaleEffect(size / 16)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// X's letter on its black tile.
struct XMark: View {
    var size: CGFloat = 14
    var body: some View {
        Text("𝕏").font(.system(size: size * 0.72, weight: .bold)).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(.black, in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
    }
}

/// A site's own icon, or its first letter until (or unless) that loads.
struct Favicon: View {
    let url: URL?
    var size: CGFloat = 14

    var body: some View {
        let host = url?.host() ?? ""
        AsyncImage(url: URL(string: "\(url?.scheme ?? "https")://\(host)/favicon.ico")) {
            $0.resizable().scaledToFit()
        } placeholder: {
            Monogram(name: host.hasPrefix("www.") ? String(host.dropFirst(4)) : host, letters: 1, fontSize: size * 0.64)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
    }
}

/// A name's initials on a colour picked from the name, where no picture is stored: a post's author, a site's icon.
struct Monogram: View {
    let name: String
    var letters = 2
    var fontSize: CGFloat = 13

    /// Each takes white text at 4.5:1 or more.
    static let fills: [UInt32] = [0x3C6E57, 0x7A4A86, 0x9A5B2C, 0x2F6088, 0x8A4250, 0x56613A]

    var body: some View {
        // Not `hashValue`, which changes with every launch.
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let words = name.split { !$0.isLetter && !$0.isNumber }
        Text(words.prefix(letters).compactMap(\.first).map(String.init).joined().uppercased())
            .font(.system(size: fontSize, weight: .semibold)).foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(hex: Self.fills[sum % Self.fills.count]))
    }
}

/// What a link holds, under its tags and note: an article's picture and summary, or a post's author and whole text.
/// Not a button, so its text can be selected. Nothing when the link has no preview.
struct SourceCard: View {
    @Environment(\.openURL) var openURL
    let item: Item

    var body: some View {
        if item.previewImage != nil || item.sourceText != nil {
            VStack(alignment: .leading, spacing: 0) {
                if let image = item.previewImage, !item.isPost { picture(image) }
                if item.isPost { post } else if let text = item.sourceText {
                    Text(text).font(.system(size: 13.5)).foregroundStyle(Theme.ink2).lineSpacing(4)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16).padding(.vertical, 14)
                }
            }
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("detail.preview")
        }
    }

    func picture(_ url: URL) -> some View {
        Theme.subtle.frame(maxWidth: .infinity).frame(height: 200)
            .overlay { AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear } }
            .clipped()
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
            .accessibilityHidden(true)
    }

    @ViewBuilder var post: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Monogram(name: item.postAuthor ?? "X").frame(width: 32, height: 32).clipShape(Circle()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.postAuthor ?? "X").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Theme.ink)
                    if let handle = item.postHandle {
                        Text("@\(handle)").font(.system(size: 12)).foregroundStyle(Theme.ink3)
                    }
                }
                .lineLimit(1)
            }
            if let text = item.sourceText {
                Text(text).font(.system(size: 14)).foregroundStyle(Theme.ink).lineSpacing(5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("detail.source.text")
            }
            if item.isPartialPost, let url = item.url.flatMap(URL.init(string:)) {
                Button("Start of a longer post") { openURL(url) }
                    .buttonStyle(.plain).clickable()
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.cobalt)
            }
            if let image = item.previewImage {
                picture(image).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(16)
    }
}

extension Item {
    /// "1290 × 3480", from the upload's details.
    var dimensions: String? {
        guard let w = meta["width"]?.numberValue, let h = meta["height"]?.numberValue, w > 0, h > 0 else { return nil }
        return "\(Int(w)) × \(Int(h))"
    }

    /// Width over height, when known.
    var mediaRatio: CGFloat? {
        guard let w = meta["width"]?.numberValue, let h = meta["height"]?.numberValue, w > 0, h > 0 else { return nil }
        return w / h
    }
}

/// When an item was saved, in a row's trailing edge: "2 Jan", with the year once it isn't this one.
func savedDate(_ item: Item) -> String {
    let date = Date(timeIntervalSince1970: Double(item.createdAt) / 1000)
    let thisYear = Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year)
    return date.formatted(thisYear ? .dateTime.day().month(.abbreviated) : .dateTime.day().month(.abbreviated).year())
}

extension Item {
    /// Opens as a note: a note or a text entry, not a day note.
    var isNoteLike: Bool { (kind == .note || kind == .text) && day == nil }
}

extension NookModel {
    /// Whether the server could still be reading a new link: signed in, and not offline or failing.
    var isFetching: Bool { connected && (syncStatus == .idle || syncStatus == .syncing) }
}
