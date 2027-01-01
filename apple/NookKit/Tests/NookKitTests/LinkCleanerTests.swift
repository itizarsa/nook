import Foundation
import Testing
@testable import NookKit

struct LinkCleanerTests {
    @Test(arguments: [
        ("https://example.com/a?utm_source=x&utm_medium=y&id=7", "https://example.com/a?id=7"),
        ("https://example.com/a?utm_source=x", "https://example.com/a"),
        ("https://example.com/a?fbclid=1&gclid=2&dclid=3&gbraid=4&wbraid=5&msclkid=6", "https://example.com/a"),
        ("https://example.com/a?mc_cid=1&mc_eid=2&igsh=3&igshid=4&_hsenc=5&_hsmi=6&mkt_tok=7", "https://example.com/a"),
        ("https://example.com/a?yclid=1&twclid=2&li_fat_id=3&vero_id=4&oly_anon_id=5&__s=6&ref=hn&ref_src=twsrc", "https://example.com/a"),
        ("https://example.com/a?UTM_Source=x&q=swift", "https://example.com/a?q=swift"),
        ("https://example.com/a?utm_source=x#section-2", "https://example.com/a#section-2"),
        ("https://example.com/a?q=a%20b&utm_campaign=z&page=2#top", "https://example.com/a?q=a%20b&page=2#top"),
        ("https://www.youtube.com/watch?v=abc&t=42&list=PL1&si=track&pp=xyz", "https://www.youtube.com/watch?v=abc&t=42&list=PL1"),
        ("https://youtu.be/abc?si=track&t=10", "https://youtu.be/abc?t=10"),
        ("https://open.spotify.com/track/1?si=track", "https://open.spotify.com/track/1"),
        ("https://x.com/user/status/1?s=20&t=abc", "https://x.com/user/status/1"),
        ("https://mobile.twitter.com/user/status/1?s=20", "https://mobile.twitter.com/user/status/1"),
        ("https://example.com/p?_bhlid=abc123&id=1", "https://example.com/p?id=1"),
        ("https://x.com/user/status/1?a=xyz&2A=1&Dk=q", "https://x.com/user/status/1"),
        ("https://twitter.com/user/status/1?lang=en#m", "https://twitter.com/user/status/1#m"),
        ("https://x.com/search?q=swift&s=20", "https://x.com/search?q=swift"),
        // The same names elsewhere are the site's own.
        ("https://example.com/search?s=swift&t=3&si=1", "https://example.com/search?s=swift&t=3&si=1"),
        ("https://example.com/a", "https://example.com/a"),
        ("https://example.com/#/route?utm_source=x", "https://example.com/#/route?utm_source=x"),
    ])
    func strips(_ input: String, _ expected: String) {
        #expect(LinkCleaner.clean(input) == expected)
    }

    @Test func captureStoresTheCleanLink() throws {
        let store = Store(try AppDatabase.inMemory())
        let item = try store.capture("https://example.com/post?utm_source=nl&id=3 #reading")
        #expect(item.url == "https://example.com/post?id=3")
        #expect(item.title == "https://example.com/post?id=3")
    }

    @Test func pendingLinkCaptureIsCleaned() {
        let c = PendingCapture(kind: .link, url: "https://youtu.be/abc?si=xyz")
        #expect(PendingCaptures.item(for: c, mediaURL: nil).url == "https://youtu.be/abc")
        #expect(c.suggestedTitle == "https://youtu.be/abc")
    }
}
