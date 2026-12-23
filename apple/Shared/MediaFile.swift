import Foundation
import UniformTypeIdentifiers

/// Local copies and downloads are named by item id, without an extension. AVKit and the share sheet need one,
/// so link the file under the item's title with the extension its MIME type gives.
func typedMediaFile(_ src: URL, mime: String?, title: String) -> URL {
    guard src.pathExtension.isEmpty, let ext = mime.flatMap({ UTType(mimeType: $0) })?.preferredFilenameExtension else { return src }
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("Shared", isDirectory: true).appendingPathComponent(src.lastPathComponent, isDirectory: true)
    let name = title.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-").prefix(80)
    let dst = dir.appendingPathComponent(name.isEmpty ? "Nook" : String(name)).appendingPathExtension(ext)
    if fm.fileExists(atPath: dst.path) { return dst }
    do {
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        do { try fm.linkItem(at: src, to: dst) } catch { try fm.copyItem(at: src, to: dst) }
        return dst
    } catch {
        return src
    }
}
