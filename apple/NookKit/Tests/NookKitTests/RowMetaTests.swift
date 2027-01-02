import Foundation
import Testing
@testable import NookKit

struct RowMetaTests {
    func link(_ url: String, title: String = "A title", body: String = "", meta: JSONObject = [:]) -> Item {
        var meta = meta
        meta["url"] = .string(url)
        return Item(kind: .link, title: title, body: body, meta: meta)
    }

    @Test func aPageShowsItsHostAndTheNoteApart() {
        let item = link("https://www.slowbakes.example/soft-water", body: "Try the 72% version first\nmore", meta: ["siteName": .string("Slow Bakes")])
        let meta = RowMeta(item)
        #expect(meta.source == .site("slowbakes.example"), "the host, never og:site_name")
        #expect(meta.note == "Try the 72% version first")
        #expect(RowMeta(link("https://a.example")).note == nil)
    }

    @Test func aNoteThatOnlyRepeatsTheURLIsNoNote() {
        #expect(RowMeta(link("https://a.example/x", body: "## https://a.example/x")).note == nil)
    }

    @Test func aPostShowsItsAuthor() {
        let url = "https://x.com/maralindqvist/status/1900000000000000000"
        #expect(RowMeta(link(url, meta: ["author": .string("Mara Lindqvist")])).source == .post("Mara Lindqvist"))
        #expect(link(url).postHandle == "maralindqvist")
        #expect(RowMeta(link(url)).source == .post("@maralindqvist"), "no name known")
        // Saved while the server still put the author in the title.
        let old = link(url, title: "Mara Lindqvist: Before I believe any…", meta: ["description": .string("Before I believe any benchmark")])
        #expect(RowMeta(old).source == .post("Mara Lindqvist"))
        #expect(RowMeta(link("https://x.com/maralindqvist")).source == .site("x.com"), "a profile is a page")
    }

    @Test func otherKindsShowTheirKind() {
        #expect(RowMeta(Item(kind: .image, title: "Ridge", body: "For the May trip")) == RowMeta(Item(kind: .image, title: "x", body: "For the May trip")))
        #expect(RowMeta(Item(kind: .video, title: "Loom")).label == "Video")
    }

    @Test func aLinkIsFetchingOnlyUntilTheServerTriesIt() {
        let url = "https://pages.example/long-read"
        let bare = link(url, title: url)
        #expect(RowMeta(bare, fetching: true).source == .fetching)
        #expect(RowMeta(bare).source == .site("pages.example"), "offline or signed out says nothing")
        #expect(RowMeta(link(url, title: url, meta: ["previewAt": .number(1)]), fetching: true).source == .site("pages.example"), "the fetch failed")
        #expect(bare.displayTitle == "pages.example/long-read")
    }

    @Test func imagesNeverShowAFileName() {
        let at = Millis(Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 12))!.timeIntervalSince1970 * 1000)
        for name in ["image", "IMG_0412", "IMG_0412.HEIC", "", "Photo", "20270102_1200"] {
            let title = Item(kind: .image, title: name, createdAt: at).displayTitle
            #expect(title.hasPrefix("Image, ") && title.contains("2"), "\(name) → \(title)")
        }
        for name in ["Image of the ridge", "Photo wall", "Whiteboard"] {
            #expect(Item(kind: .image, title: name).displayTitle == name)
        }
    }

    @Test func longAddressesKeepTheHostAndTheLastPart() {
        #expect(Address.short("https://www.example.com/") == "example.com")
        let long = Address.short("https://developers.example.com/durable-objects/best-practices/rules-of-durable-objects/")
        #expect(long == "developers.example.com/…/rules-of-durable-objects")
        #expect(Address.short("https://a.example/\(String(repeating: "x", count: 200))").count <= 64)
    }

    @Test func sourceTextPrefersTheWholeTextAndKnowsACutPost() {
        let url = "https://x.com/a/status/1"
        #expect(link(url, meta: ["text": .string("whole"), "description": .string("cut")]).sourceText == "whole")
        #expect(link(url, meta: ["description": .string(String(repeating: "a", count: 270) + "…")]).isPartialPost)
        #expect(!link(url, meta: ["description": .string("Short…")]).isPartialPost)
        let text = JSONValue.string(String(repeating: "a", count: 270) + "…")
        #expect(link(url, meta: ["text": text, "textState": .string("partial")]).isPartialPost)
        #expect(!link(url, meta: ["text": text]).isPartialPost, "a whole post may end in …")
    }
}
