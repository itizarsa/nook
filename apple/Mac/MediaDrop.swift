import AppKit
import NookKit
import SwiftUI
import UniformTypeIdentifiers

/// Images, videos and links dropped or pasted onto the window or the capture panel. Each becomes a
/// `PendingCapture` and takes the Share Extension's path (`NookModel.addCaptures`): full copies kept locally until
/// sync uploads them; sent to Do, Plan, Today or Note, one task (or note) mentions each.
@MainActor
enum MediaDrop {
    static let types: [UTType] = [.fileURL, .url, .image, .movie]

    /// Takes in what `providers` hold. `title` names the task or note a non-Inbox destination makes, or is the note
    /// on an Inbox capture. Calls `done` with the toast. Returns false when nothing could be read synchronously
    /// (nothing it understands), so a drop can be refused.
    @discardableResult
    static func capture(_ providers: [NSItemProvider], to destination: CaptureDestination, title: String = "", tags: [String] = [],
                        model: NookModel, done: @escaping (String) -> Void) -> Bool {
        guard model.acceptsMedia, !providers.isEmpty else { return false }
        let target = destination == .inbox ? nil : PendingCapture.TaskTarget(title: title, destination: destination)
        let note = destination == .inbox && !title.isEmpty ? title : nil
        Task {
            var pending: [(PendingCapture, URL?)] = []
            for p in providers {
                if var c = await load(p, note: note, target: target) {
                    if !tags.isEmpty { c.0.tags = tags }
                    pending.append(c)
                }
            }
            guard !pending.isEmpty else { return done("Nook keeps images, videos and links") }
            let stored = model.addCaptures(pending)
            if stored.isEmpty { return done("Couldn't save that") }
            done(destination == .inbox && pending.count > 1 ? "Saved \(pending.count) items to Inbox" : destination.toast)
        }
        return true
    }

    /// The pasteboard's media or file, as providers; empty when it holds none.
    static func pasteboardProviders(_ pb: NSPasteboard = .general) -> [NSItemProvider] {
        let files = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if !files.isEmpty { return files.compactMap { NSItemProvider(contentsOf: $0) } }
        for type in [NSPasteboard.PasteboardType.png, .tiff] {
            if let data = pb.data(forType: type) {
                return [NSItemProvider(item: data as NSData, typeIdentifier: type == .png ? UTType.png.identifier : UTType.tiff.identifier)]
            }
        }
        return []
    }

    static func load(_ p: NSItemProvider, note: String?, target: PendingCapture.TaskTarget?) async -> (PendingCapture, URL?)? {
        if let type = p.registeredContentTypes.first(where: { $0.conforms(to: .image) || $0.conforms(to: .audiovisualContent) }),
           let file = await copy(p, type) {
            return media(file, type: type, name: p.suggestedName, note: note, target: target)
        }
        guard p.canLoadObject(ofClass: URL.self), let url = await url(p) else { return nil }
        if url.isFileURL {
            guard let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType,
                  type.conforms(to: .image) || type.conforms(to: .audiovisualContent),
                  let file = copy(url) else { return nil }
            return media(file, type: type, name: url.deletingPathExtension().lastPathComponent, note: note, target: target)
        }
        guard ["http", "https"].contains(url.scheme ?? "") else { return nil }
        return (PendingCapture(kind: .link, url: url.absoluteString, note: note, task: target), nil)
    }

    static func media(_ file: URL, type: UTType, name: String?, note: String?, target: PendingCapture.TaskTarget?) -> (PendingCapture, URL?) {
        let image = type.conforms(to: .image)
        let name = name.flatMap { $0.isEmpty ? nil : $0 }
        return (PendingCapture(kind: image ? .image : .video, title: name, note: note,
                               mime: type.preferredMIMEType ?? (image ? "image/png" : "video/mp4"), task: target), file)
    }

    /// The provider's `type` as a file of our own, since its copy is gone once the callback returns.
    static func copy(_ p: NSItemProvider, _ type: UTType) async -> URL? {
        await withCheckedContinuation { c in
            _ = p.loadFileRepresentation(for: type, openInPlace: false) { url, _, _ in
                c.resume(returning: url.flatMap(copy))
            }
        }
    }

    nonisolated static func copy(_ url: URL) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("nook-drop-\(newID())", isDirectory: true)
        let dst = dir.appendingPathComponent(url.lastPathComponent)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: url, to: dst)
            return dst
        } catch {
            return nil
        }
    }

    static func url(_ p: NSItemProvider) async -> URL? {
        await withCheckedContinuation { c in
            _ = p.loadObject(ofClass: URL.self) { url, _ in c.resume(returning: url) }
        }
    }
}

extension View {
    /// Accepts media and link drops, outlined in cobalt while one hovers.
    func mediaDrop(_ targeted: Binding<Bool>, cornerRadius: CGFloat = 0, perform: @escaping ([NSItemProvider]) -> Bool) -> some View {
        onDrop(of: MediaDrop.types, isTargeted: targeted, perform: perform)
            .overlay {
                if targeted.wrappedValue {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Theme.cobalt, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .background(Theme.cobaltTint.opacity(0.4), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}
