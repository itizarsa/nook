import NookKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The Share Extension. It never signs in or touches the network: each share becomes a pending capture in the
/// App Group, and the app takes it into the Inbox on its next launch, foreground or sync.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let model = ShareModel(items: extensionContext?.inputItems as? [NSExtensionItem] ?? []) { [weak self] saved in
            if saved {
                self?.extensionContext?.completeRequest(returningItems: nil)
            } else {
                self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
            }
        }
        let host = UIHostingController(rootView: ShareView(model: model))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.backgroundColor = .clear
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}

/// One attachment, loaded and ready to write.
struct Draft: Identifiable {
    let id = newID()
    var kind: PendingCapture.Kind
    var title: String?
    var text: String?
    var url: String?
    var file: URL?
    var mime: String?

    var nookKind: Kind {
        switch kind {
        case .link: .link
        case .text: .text
        case .image: .image
        case .video: .video
        }
    }

    var label: String {
        switch kind {
        case .link: title ?? url ?? "Link"
        case .text: text.map { String($0.prefix(120)) } ?? "Text"
        case .image: title ?? "Image"
        case .video: title ?? "Video"
        }
    }

    var meta: String {
        switch kind {
        case .link: url.flatMap { URL(string: $0)?.host() } ?? ""
        case .text: "Text"
        case .image, .video:
            file.flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }
                .map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? ""
        }
    }
}

@MainActor @Observable
final class ShareModel {
    enum Phase: Equatable { case loading, ready, saved, failed(String) }

    var phase = Phase.loading
    var drafts: [Draft] = []
    var note = ""
    let captures = PendingCaptures.shared()
    let finish: (Bool) -> Void

    init(items: [NSExtensionItem], finish: @escaping (Bool) -> Void) {
        self.finish = finish
        Task { await load(items) }
    }

    func load(_ items: [NSExtensionItem]) async {
        guard captures != nil else {
            phase = .failed("Nook's shared folder isn't available. Reinstall Nook from AltStore.")
            return
        }
        for item in items {
            let title = (item.attributedContentText ?? item.attributedTitle)?.string
            for provider in item.attachments ?? [] {
                if let draft = await Self.draft(provider, title: title) { drafts.append(draft) }
            }
        }
        // Safari sends the page both as a URL and as its text: keep the link.
        let links = Set(drafts.compactMap(\.url))
        drafts.removeAll { $0.kind == .text && links.contains($0.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") }
        phase = drafts.isEmpty ? .failed("Nook can't save this.") : .ready
    }

    func save() {
        guard let captures, phase == .ready else { return }
        do {
            let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            for d in drafts {
                try captures.add(PendingCapture(kind: d.kind, title: d.title, text: d.text, url: d.url,
                                                note: note.isEmpty ? nil : note, mime: d.mime), media: d.file)
            }
            phase = .saved
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                finish(true)
            }
        } catch {
            phase = .failed("Couldn't save: \(error.localizedDescription)")
        }
    }

    func cancel() {
        for file in drafts.compactMap(\.file) { try? FileManager.default.removeItem(at: file) }
        finish(false)
    }

    static func draft(_ p: NSItemProvider, title: String?) async -> Draft? {
        if p.hasItemConformingToTypeIdentifier(UTType.movie.identifier), let (file, mime) = await copyFile(p, .movie) {
            return Draft(kind: .video, title: name(file), file: file, mime: mime)
        }
        if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            if let (file, mime) = await copyFile(p, .image) { return Draft(kind: .image, title: name(file), file: file, mime: mime) }
            // Screenshots and some apps hand over only an in-memory image.
            if let image = try? await p.loadItem(forTypeIdentifier: UTType.image.identifier) as? UIImage, let data = image.jpegData(compressionQuality: 0.9) {
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(newID()).jpg")
                guard (try? data.write(to: file)) != nil else { return nil }
                return Draft(kind: .image, file: file, mime: "image/jpeg")
            }
            return nil
        }
        if p.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           let url = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL, !url.isFileURL {
            let title = title?.trimmingCharacters(in: .whitespacesAndNewlines)
            return Draft(kind: .link, title: title == url.absoluteString || title?.isEmpty == true ? nil : title, url: url.absoluteString)
        }
        if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
           let text = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: trimmed), ["http", "https"].contains(url.scheme) { return Draft(kind: .link, url: trimmed) }
            return trimmed.isEmpty ? nil : Draft(kind: .text, text: text)
        }
        return nil
    }

    /// Copies the provider's file out of its short-lived location into our temporary directory.
    static func copyFile(_ p: NSItemProvider, _ type: UTType) async -> (URL, String?)? {
        await withCheckedContinuation { cont in
            _ = p.loadFileRepresentation(for: type, openInPlace: false) { url, _, _ in
                guard let url else { return cont.resume(returning: nil) }
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent(newID(), isDirectory: true)
                let dst = dir.appendingPathComponent(url.lastPathComponent)
                do {
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: url, to: dst)
                    cont.resume(returning: (dst, UTType(filenameExtension: dst.pathExtension)?.preferredMIMEType))
                } catch {
                    cont.resume(returning: nil)
                }
            }
        }
    }

    static func name(_ file: URL) -> String? {
        let base = file.deletingPathExtension().lastPathComponent
        return base.isEmpty ? nil : base
    }
}

/// Alcove's compose card: Cancel and Save over what is being saved and an optional note.
struct ShareView: View {
    @Bindable var model: ShareModel
    @FocusState var noteFocused: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    switch model.phase {
                    case .loading:
                        ProgressView().frame(maxWidth: .infinity).listRowBackground(Theme.surface)
                    case .failed(let message):
                        Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.ink2)
                            .accessibilityIdentifier("share.error")
                    case .ready, .saved:
                        ForEach(model.drafts) { d in
                            HStack(spacing: 12) {
                                Image(systemName: Theme.symbol(d.nookKind)).foregroundStyle(Theme.cobalt).frame(width: 22)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(d.label).font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(2)
                                    if !d.meta.isEmpty { Text(d.meta).font(.system(size: 12.5)).foregroundStyle(Theme.ink2).lineLimit(1) }
                                }
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("share.draft")
                        }
                    }
                } header: {
                    Text("TO INBOX").font(.mono(11.5, .semibold)).foregroundStyle(Theme.ink3)
                }
                .listRowBackground(Theme.surface)

                if model.phase == .ready || model.phase == .saved {
                    Section {
                        TextField("Add a note", text: $model.note, axis: .vertical)
                            .lineLimit(1...5)
                            .focused($noteFocused)
                            .accessibilityIdentifier("share.note")
                    }
                    .listRowBackground(Theme.surface)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .overlay {
                if model.phase == .saved {
                    Label("Saved to Inbox", systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.surface)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Theme.ink, in: Capsule())
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                        .accessibilityIdentifier("share.saved")
                }
            }
            .animation(Motion.snappy, value: model.phase)
            .sensoryFeedback(.success, trigger: model.phase == .saved)
            .navigationTitle("Nook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.cancel() }.disabled(model.phase == .saved)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { noteFocused = false; model.save() }
                        .fontWeight(.semibold)
                        .disabled(model.phase != .ready)
                        .accessibilityIdentifier("share.save")
                }
            }
        }
        .tint(Theme.cobalt)
    }
}
