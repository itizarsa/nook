import NookKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The Share Extension. It never signs in: each share becomes a pending capture in the App Group, which it then
/// uploads with the app's shared login (`ShareUpload`). If that fails, the app takes it in on its next launch.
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

    /// What the title field starts with: the page title or URL, the text's first line, or the file name.
    var suggestedTitle: String { PendingCapture(kind: kind, title: title, text: text, url: url).suggestedTitle }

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
    enum Phase: Equatable { case loading, ready, uploading, saved, failed(String) }

    var phase = Phase.loading
    var drafts: [Draft] = []
    var title = ""
    var note = ""
    var destination = CaptureDestination.inbox
    let captures = PendingCaptures.shared()
    let finish: (Bool) -> Void

    init(items: [NSExtensionItem], finish: @escaping (Bool) -> Void) {
        self.finish = finish
        Task { await load(items) }
    }

    func load(_ items: [NSExtensionItem]) async {
        guard captures != nil else {
            phase = .failed("Nook's shared folder isn't available. Reinstall Nook from TestFlight.")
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
        title = drafts.first?.suggestedTitle ?? ""
        phase = drafts.isEmpty ? .failed("Nook can't save this.") : .ready
    }

    func save() {
        guard let captures, phase == .ready else { return }
        do {
            let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            // Do, Plan and Today make one task that mentions every attachment, Note one note (shared text is its
            // body); Inbox saves each as it is.
            let task = destination == .inbox ? nil
                : PendingCapture.TaskTarget(title: title.isEmpty ? drafts[0].suggestedTitle : title, destination: destination)
            for (i, d) in drafts.enumerated() {
                // In the Inbox the typed title names the first item (the only one, for almost every share).
                let itemTitle = task == nil && i == 0 && !title.isEmpty ? title : d.title
                try captures.add(PendingCapture(kind: d.kind, title: itemTitle, text: d.text, url: d.url,
                                                note: note.isEmpty ? nil : note, mime: d.mime, task: task), media: d.file)
            }
            phase = .uploading
            Task {
                await upload(captures)
                phase = .saved
                try? await Task.sleep(for: .milliseconds(700))
                finish(true)
            }
        } catch {
            phase = .failed("Couldn't save: \(error.localizedDescription)")
        }
    }

    /// Sends the share now, for up to 10 seconds; a slow or failed upload is left for the app.
    func upload(_ captures: PendingCaptures) async {
        guard let settings = SyncSettings.shared(secrets: KeychainStore(accessGroup: AppGroup.identifier)) else { return }
        let task = Task { await ShareUpload.run(captures, settings: settings) }
        let timeout = Task { try? await Task.sleep(for: .seconds(10)); task.cancel() }
        _ = await task.value
        timeout.cancel()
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
            if let (file, mime) = await copyFile(p, .image) {
                // Some apps hand over an archived UIImage as the "file": keep the image inside it.
                ArchivedImage.repair(file)
                return Draft(kind: .image, title: name(file), file: file, mime: mime)
            }
            // Screenshots and some apps hand over only an in-memory image.
            if let data = await load(p, .image, { ($0 as? UIImage)?.jpegData(compressionQuality: 0.9) }) {
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(newID()).jpg")
                guard (try? data.write(to: file)) != nil else { return nil }
                return Draft(kind: .image, file: file, mime: "image/jpeg")
            }
            return nil
        }
        if p.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           let url = await load(p, .url, { $0 as? URL }), !url.isFileURL {
            let title = title?.trimmingCharacters(in: .whitespacesAndNewlines)
            return Draft(kind: .link, title: title == url.absoluteString || title?.isEmpty == true ? nil : title, url: url.absoluteString)
        }
        if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
           let text = await load(p, .plainText, { $0 as? String }) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: trimmed), ["http", "https"].contains(url.scheme) { return Draft(kind: .link, url: trimmed) }
            return trimmed.isEmpty ? nil : Draft(kind: .text, text: text)
        }
        return nil
    }

    /// Loads the provider's item and converts it in the callback, so only a Sendable value crosses
    /// back: the async `loadItem` returns `any NSSecureCoding`, which older SDKs don't mark Sendable.
    static func load<T: Sendable>(_ p: NSItemProvider, _ type: UTType, _ convert: @escaping @Sendable (NSSecureCoding?) -> T?) async -> T? {
        await withCheckedContinuation { cont in
            p.loadItem(forTypeIdentifier: type.identifier, options: nil) { item, _ in cont.resume(returning: convert(item)) }
        }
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

/// Alcove's compose card, laid out like the iPhone capture bar: a title, what is attached, a note, and the
/// Inbox, Do, Plan, Today and Note pills.
struct ShareView: View {
    @Bindable var model: ShareModel
    @FocusState var focus: Field?

    enum Field { case title, note }

    var ready: Bool { [.ready, .uploading, .saved].contains(model.phase) }

    var body: some View {
        NavigationStack {
            List {
                if ready {
                    Section {
                        TextField("Title", text: $model.title, axis: .vertical)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1...3)
                            .focused($focus, equals: .title)
                            .accessibilityIdentifier("share.title")
                        TextField("Add a note", text: $model.note, axis: .vertical)
                            .font(.system(size: 15))
                            .lineLimit(1...5)
                            .focused($focus, equals: .note)
                            .accessibilityIdentifier("share.note")
                    }
                    .listRowBackground(Theme.surface)

                    Section {
                        DestinationPills(selection: $model.destination, idPrefix: "share")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                            .listRowBackground(Color.clear)
                    } footer: {
                        Text(hint).font(.system(size: 12)).foregroundStyle(Theme.ink3)
                    }
                }

                Section {
                    switch model.phase {
                    case .loading:
                        ProgressView().frame(maxWidth: .infinity).listRowBackground(Theme.surface)
                    case .failed(let message):
                        Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.ink2)
                            .accessibilityIdentifier("share.error")
                    case .ready, .uploading, .saved:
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
                    Text(model.destination == .inbox ? "TO INBOX" : "ATTACHED").font(.mono(11.5, .semibold)).foregroundStyle(Theme.ink3)
                }
                .listRowBackground(Theme.surface)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .overlay {
                if model.phase == .saved {
                    Label(model.destination.toast, systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.surface)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Theme.ink, in: Capsule())
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                        .accessibilityIdentifier("share.saved")
                }
            }
            .animation(Motion.snappy, value: model.phase)
            .animation(Motion.snappy, value: model.destination)
            .sensoryFeedback(.success, trigger: model.phase == .saved)
            .sensoryFeedback(.selection, trigger: model.destination)
            .navigationTitle("Nook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.cancel() }.disabled(model.phase == .saved || model.phase == .uploading)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.phase == .uploading {
                        ProgressView().accessibilityIdentifier("share.uploading")
                    } else {
                        Button(model.destination == .inbox ? "Save" : "Add") { focus = nil; model.save() }
                            .fontWeight(.semibold)
                            .disabled(model.phase != .ready)
                            .accessibilityIdentifier("share.save")
                    }
                }
            }
        }
        .tint(Theme.cobalt)
    }

    var hint: String {
        switch model.destination {
        case .inbox: "Saved to the Inbox and the Library."
        case .do: "A task in Do, with this attached."
        case .plan: "A task in Plan, with this attached."
        case .today: "A Do task, blocked at the next free half hour today."
        case .note: "A note in Notes: text becomes its body, anything else is attached."
        }
    }
}
