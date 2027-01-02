import CoreGraphics
import CoreText
import Foundation
import GRDB
import ImageIO

/// A second synthetic dataset (`-uitestGallery YES`) with real pictures: an article, X posts, a tall image, tasks with
/// checklists. Screenshots and the peek's tests use it; nothing in it is anyone's data.
public enum SampleGallery {
    public static func load(into appDB: AppDatabase, media: LocalMedia, now: Date = Date(), calendar: Calendar = .current) throws {
        let ms = Millis(now.timeIntervalSince1970 * 1000), hour: Millis = 3_600_000
        func tags(_ t: String...) -> JSONValue { .array(t.map(JSONValue.string)) }
        try FileManager.default.createDirectory(at: media.dir, withIntermediateDirectories: true)
        let hero = media.dir.appendingPathComponent("loaf.png")
        try png(1280, 670, to: hero, loaf)

        var items: [Item] = []
        func saved(_ kind: Kind, _ title: String, _ body: String = "", age: Millis, inbox: Bool = true, _ meta: JSONObject) -> Item {
            let item = Item(kind: kind, title: title, body: body, meta: meta, inboxAt: inbox ? ms - age * hour : nil, createdAt: ms - age * hour)
            items.append(item)
            return item
        }
        func task(_ title: String, _ q: Quadrant, _ body: String = "", _ tag: String? = nil) -> Item {
            let item = Item(kind: .task, title: title, body: body, meta: tag.map { ["tags": tags($0)] } ?? [:], quadrant: q,
                            createdAt: ms - 100 * hour + Millis(items.count) * 1000)
            items.append(item)
            return item
        }

        _ = saved(.link, "Sourdough with soft water: what changes", "Try the 72% version first, then drop the salt to 1.8%.", age: 1, [
            "url": .string("https://slowbakes.example/soft-water-sourdough"), "previewAt": .number(1), "tags": tags("bread", "kitchen"),
            "image": .string(hero.absoluteString),
            "description": .string("Soft water slackens the dough and speeds up the first rise. Three bakes side by side, with the hydration and salt changes that brought the crumb back."),
        ])
        _ = saved(.link, "Five checks before you trust a benchmark", age: 2, [
            "url": .string("https://x.com/maralindqvist/status/1900000000000000000"), "previewAt": .number(1), "siteName": .string("X"),
            "author": .string("Mara Lindqvist"), "handle": .string("maralindqvist"), "tags": tags("testing"),
            "description": .string("Before I believe any benchmark I run five checks:\n\n1. Same machine, same power mode.\n2. Warm the cache, or clear it. Say which.\n3. Thirty runs, and show the spread.\n4. Swap the order and run again.\n5. Break the code on purpose. If the number doesn't move, it isn't measuring your change.\n\nMost surprises I've chased came down to the fourth one."),
        ])
        let tall = saved(.image, "Cone 6 matte glaze firing schedule", "Use the slow cool for the grey test tiles.", age: 3, [
            "mime": .string("image/png"), "width": .number(1290), "height": .number(3480), "tags": tags("ceramics"),
            "text": .string("Cone 6 matte glaze firing. Small electric kiln, full load. Warm up, 0 to 120 °C, 60 °C an hour. Lid open 2 cm. Hold until no steam shows on a cold mirror."),
        ])
        try png(1290, 3480, to: media.url(for: tall.id), schedule)
        let ridge = saved(.image, "Ridge walk route and water stops", "For the May trip", age: 26, [
            "mime": .string("image/png"), "width": .number(1200), "height": .number(800),
        ])
        try png(1200, 800, to: media.url(for: ridge.id), ridges)
        _ = saved(.link, "Choosing a hand plane for a small workshop", age: 28, [
            "url": .string("https://benchnotes.example/hand-planes"), "previewAt": .number(1), "tags": tags("woodwork"),
            "description": .string("A low-angle block plane covers most small jobs. Spend the rest on sharpening stones, and learn to read grain before buying a longer plane."),
        ])
        _ = saved(.link, "How a small library moved off its old catalogue", "Ask about the export step", age: 72, [
            "url": .string("https://x.com/teookafor/status/1900000000000000001"), "previewAt": .number(1), "siteName": .string("X"),
            "author": .string("Teo Okafor"), "handle": .string("teookafor"),
            "description": .string("We moved forty thousand records in a weekend. The data was the easy half. The hard half was finding out which fields people really used."),
        ])
        let quote = saved(.link, "Flat roof repair: what a quote should list", age: 96, inbox: false, [
            "url": .string("https://homeworks.example/flat-roof-quotes"), "previewAt": .number(1),
        ])

        let roof = task("Get the workshop roof fixed before the rain", .do, """
            Two quotes so far. The second one includes new flashing, so compare like with like.

            - [x] Send photos of the north corner
            - [x] Ask both for a start date
            - [ ] Pick one and pay the deposit

            \(Mentions.token(title: quote.title, id: quote.id))
            """, "home")
        _ = task("Reply to the school about the visit", .do)
        _ = task("Book the boiler service", .do, "", "home")
        _ = task("Plan the spring planting", .plan)
        _ = task("Draft the reading list", .plan, "- [ ] Fiction\n- [ ] Essays")
        _ = task("Collect the parcel", .delegate)

        let all = items
        let block = Block(date: dayString(now, calendar: calendar), startMin: 14 * 60 + 30, endMin: 15 * 60, itemId: roof.id, title: roof.title)
        try appDB.writer.write { db in
            for item in all { try item.save(db) }
            try block.save(db)
            try MentionLink(fromId: roof.id, toId: quote.id).save(db)
        }
    }

    // MARK: Pictures

    static func png(_ w: Int, _ h: Int, to url: URL, _ draw: (CGContext, CGFloat, CGFloat) -> Void) throws {
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        draw(ctx, CGFloat(w), CGFloat(h))
        guard let image = ctx.makeImage(), let dst = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(dst, image, nil)
        guard CGImageDestinationFinalize(dst) else { throw CocoaError(.fileWriteUnknown) }
    }

    static func rgb(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    static func loaf(_ c: CGContext, _ w: CGFloat, _ h: CGFloat) {
        c.setFillColor(rgb(0xD9C7A8)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.setFillColor(rgb(0x8A6A4A)); c.fill(CGRect(x: 0, y: 0, width: w, height: h * 0.3))
        c.setFillColor(rgb(0x6F5238)); c.fillEllipse(in: CGRect(x: w * 0.18, y: h * 0.2, width: w * 0.64, height: h * 0.16))
        c.saveGState()
        c.clip(to: CGRect(x: 0, y: h * 0.27, width: w, height: h))
        c.setFillColor(rgb(0xB5763A)); c.fillEllipse(in: CGRect(x: w * 0.2, y: -h * 0.3, width: w * 0.6, height: h * 1.2))
        c.setFillColor(rgb(0xCF9450)); c.fillEllipse(in: CGRect(x: w * 0.26, y: h * 0.1, width: w * 0.48, height: h * 0.7))
        c.setStrokeColor(rgb(0xF0DDB4)); c.setLineWidth(h * 0.035); c.setLineCap(.round)
        for x in [0.38, 0.49, 0.6] {
            c.move(to: CGPoint(x: w * x, y: h * 0.76))
            c.addQuadCurve(to: CGPoint(x: w * (x + 0.07), y: h * 0.46), control: CGPoint(x: w * (x + 0.07), y: h * 0.66))
        }
        c.strokePath()
        c.restoreGState()
    }

    static func ridges(_ c: CGContext, _ w: CGFloat, _ h: CGFloat) {
        c.setFillColor(rgb(0xB9D3DC)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.setFillColor(rgb(0xF4E1AE)); c.fillEllipse(in: CGRect(x: w * 0.7, y: h * 0.64, width: h * 0.22, height: h * 0.22))
        func hill(_ color: UInt32, _ points: [(CGFloat, CGFloat)]) {
            c.setFillColor(rgb(color)); c.move(to: .zero)
            for (x, y) in points { c.addLine(to: CGPoint(x: w * x, y: h * y)) }
            c.addLine(to: CGPoint(x: w, y: 0)); c.fillPath()
        }
        hill(0x5F8B8B, [(0, 0.28), (0.24, 0.66), (0.4, 0.4), (0.56, 0.78), (0.82, 0.3), (1, 0.52)])
        hill(0x325A5C, [(0, 0.14), (0.3, 0.24), (0.7, 0.12), (1, 0.22)])
    }

    static func schedule(_ c: CGContext, _ w: CGFloat, _ h: CGFloat) {
        c.setFillColor(rgb(0xF6F1E7)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: UInt32, bold: Bool = false) {
            let font = CTFontCreateUIFontForLanguage(bold ? .emphasizedSystem : .system, size, nil)!
            let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, [
                kCTFontAttributeName: font, kCTForegroundColorAttributeName: rgb(color),
            ] as CFDictionary))
            c.textPosition = CGPoint(x: x, y: h - y)
            CTLineDraw(line, c)
        }
        text("Cone 6 matte glaze firing", 80, 150, 62, 0x2B241C, bold: true)
        text("Small electric kiln, full load", 80, 215, 34, 0x75695A)
        let steps = [("Warm up", "0 to 120 °C", "60 °C an hour", "Lid open 2 cm. Hold until no steam shows on a cold mirror."),
                     ("Slow climb", "120 to 600 °C", "100 °C an hour", "Close the lid at 250 °C. Listen for cracking around 573 °C."),
                     ("Main climb", "600 to 1000 °C", "150 °C an hour", "Bungs in. Check the cone through the top spy hole."),
                     ("Soak", "1222 °C", "Hold 15 min", "Cone 6 should be bending, tip level with its base."),
                     ("Cool", "1222 to 900 °C", "80 °C an hour", "Slow cooling grows the matte crystals. Don't open the bungs."),
                     ("Rest", "Below 120 °C", "Overnight", "Crack the lid at 120 °C, unload under 50 °C.")]
        for i in 0..<18 {
            let (name, range, rate, note) = steps[i % steps.count]
            let y = 290 + CGFloat(i) * 175
            c.setFillColor(rgb(0xD9CFBD)); c.fill(CGRect(x: 80, y: h - y, width: w - 160, height: 2))
            text(name, 80, y + 62, 34, 0x2B241C, bold: true)
            text(range, 380, y + 62, 34, 0x2B241C)
            text(rate, 780, y + 62, 34, 0x2B241C)
            text(note, 380, y + 116, 30, 0x5E5346)
        }
    }
}
