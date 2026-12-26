import Foundation
import Testing
import NookKit

struct BundleVersionTests {
    static let info: [String: String] = ["CFBundleName": "Nook", "CFBundleShortVersionString": "0.2.2", "CFBundleVersion": "7"]

    @Test func readsTheVersionFromXMLAndBinaryPlists() throws {
        for format in [PropertyListSerialization.PropertyListFormat.xml, .binary] {
            let data = try PropertyListSerialization.data(fromPropertyList: Self.info, format: format, options: 0)
            #expect(BundleVersion.shortVersion(plist: data) == "0.2.2")
        }
        let empty = try PropertyListSerialization.data(fromPropertyList: ["CFBundleShortVersionString": ""], format: .xml, options: 0)
        #expect(BundleVersion.shortVersion(plist: empty) == nil)
        #expect(BundleVersion.shortVersion(plist: Data("<?xml version=\"1.0\"?><plist><dict><key>CFBundle".utf8)) == nil, "half-written")
        #expect(BundleVersion.shortVersion(plist: Data()) == nil)
    }

    @Test func onlyAnotherVersionCounts() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("nook-relaunch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let plist = dir.appendingPathComponent("Info.plist")
        #expect(BundleVersion.installedOther(at: plist, running: "0.2.2") == nil, "missing while the bundle is swapped")
        try PropertyListSerialization.data(fromPropertyList: Self.info, format: .binary, options: 0).write(to: plist)
        #expect(BundleVersion.installedOther(at: plist, running: "0.2.2") == nil)
        #expect(BundleVersion.installedOther(at: plist, running: "0.2.1") == "0.2.2")
    }
}
