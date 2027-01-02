import NookKit
import SwiftUI

/// Alcove tokens (DESIGN.md). Every colour has a light and a dark value and follows the appearance.
enum Theme {
    // Paper
    static let canvas = Color(light: 0xF5F7FA, dark: 0x14181F)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1C222C)
    static let sidebar = Color(light: 0xE9EEF5, dark: 0x11151C)
    static let inspector = Color(light: 0xF8FAFC, dark: 0x171C25)
    /// Sheets and the floating capture bar, a step above the surface.
    static let raised = Color(light: 0xFFFFFF, dark: 0x232A36)
    static let subtle = Color(light: 0xEDF1F7, dark: 0x242B37)
    /// Chips and tags: a plate that still shows on `raised`. Its text is `ink2` or `ink`.
    static let chip = Color(light: 0xEDF1F7, dark: 0x2B3341)
    static let line = Color(light: 0xDDE3EC, dark: 0xFFFFFF, darkAlpha: 0.085)
    static let strongLine = Color(light: 0xCBD4E1, dark: 0xFFFFFF, darkAlpha: 0.14)
    // Ink
    static let ink = Color(light: 0x141923, dark: 0xF1F4F8)
    static let ink2 = Color(light: 0x4B5566, dark: 0xA6B0C0)
    static let ink3 = Color(light: 0x667287, dark: 0x8A95A8)
    // Accent
    static let cobalt = Color(light: 0x1B56D6, dark: 0x5E94FF)
    static let cobaltTint = Color(light: 0x1B56D6, dark: 0x5E94FF, lightAlpha: 0.10, darkAlpha: 0.16)
    /// Under white text or a white mark: in dark, `cobalt` is too light for white to read on.
    static let cobaltFill = Color(light: 0x1B56D6, dark: 0x2F68DE)
    static let doFill = Color(hex: 0xD63C2F)
    static let live = Color(light: 0x1D9666, dark: 0x35C98E)
    /// A selected sidebar row: a lifted white pill in light, a soft glass plate in dark.
    static let selection = Color(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.85, darkAlpha: 0.09)

    static func q(_ q: Quadrant) -> Color {
        switch q {
        case .do: Color(light: 0xD63C2F, dark: 0xFF6659)
        case .plan: cobalt
        case .delegate: Color(light: 0xB57912, dark: 0xE5AA3E)
        case .drop: Color(light: 0x7C8799, dark: 0x8A95A8)
        }
    }

    static func qTint(_ quadrant: Quadrant) -> Color {
        switch quadrant {
        case .do: Color(light: 0xD63C2F, dark: 0xFF6659, lightAlpha: 0.09, darkAlpha: 0.17)
        case .plan: Color(light: 0x1B56D6, dark: 0x5E94FF, lightAlpha: 0.09, darkAlpha: 0.17)
        case .delegate: Color(light: 0xB57912, dark: 0xE5AA3E, lightAlpha: 0.09, darkAlpha: 0.17)
        case .drop: Color(light: 0x7C8799, dark: 0x8A95A8, lightAlpha: 0.09, darkAlpha: 0.17)
        }
    }

    /// The quadrant's job in a few words, as the Matrix headers say it.
    static func job(_ q: Quadrant) -> String {
        switch q {
        case .do: "Urgent & important"
        case .plan: "Important, schedule"
        case .delegate: "Urgent, hand off"
        case .drop: "Neither, let go"
        }
    }

    static func shortName(_ q: Quadrant) -> String { q == .delegate ? "Del" : q.name }

    static func symbol(_ kind: Kind) -> String {
        switch kind {
        case .note: "doc.text"
        case .task: "checkmark.circle"
        case .link: "link"
        case .image: "photo"
        case .video: "play.rectangle"
        case .text: "text.quote"
        case .question: "sparkles"
        }
    }
}

/// SF Mono, for timestamps, counts and keycaps only.
extension Font {
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .monospaced) }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    /// A colour that follows the view's light or dark appearance.
    init(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) {
        func rgb(_ hex: UInt32) -> (CGFloat, CGFloat, CGFloat) {
            (CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255)
        }
        let (l, d) = (rgb(light), rgb(dark))
        #if os(iOS)
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: d.0, green: d.1, blue: d.2, alpha: darkAlpha)
                : UIColor(red: l.0, green: l.1, blue: l.2, alpha: lightAlpha)
        })
        #else
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: d.0, green: d.1, blue: d.2, alpha: darkAlpha)
                : NSColor(srgbRed: l.0, green: l.1, blue: l.2, alpha: lightAlpha)
        })
        #endif
    }
}

/// Springs, never fixed-duration eases, so any motion can be grabbed and redirected mid-flight.
/// Callers pass `reduceMotion` and get a plain cross-fade instead of travel.
enum Motion {
    /// Default UI change: critically damped, no overshoot.
    static let snappy = Animation.spring(response: 0.3, dampingFraction: 1)
    /// Something moved to a new place.
    static let move = Animation.spring(response: 0.4, dampingFraction: 1)
    /// Landing after a flick or drag that carried momentum.
    static let land = Animation.spring(response: 0.38, dampingFraction: 0.8)
    /// Reduce Motion: a short fade, no travel.
    static let fade = Animation.easeInOut(duration: 0.15)

    static func pick(_ animation: Animation, reduce: Bool) -> Animation { reduce ? fade : animation }

    /// Where a flick comes to rest: Apple's deceleration projection (rate 0.998).
    static func project(_ velocity: CGFloat, rate: CGFloat = 0.998) -> CGFloat {
        velocity / 1000 * rate / (1 - rate)
    }
}

/// The quadrant glyph (DESIGN.md "Glyphs, not rings"): diamond-dot Do, half-ring Plan, arrow-outward
/// Delegate, dashed Drop. Filled with a check once done.
struct QuadrantGlyph: View {
    let quadrant: Quadrant
    var done = false
    var size: CGFloat = 17

    var body: some View {
        let c = Theme.q(quadrant)
        ZStack {
            if done {
                Circle().fill(c.opacity(0.85))
                Image(systemName: "checkmark").font(.system(size: size * 0.52, weight: .bold)).foregroundStyle(.white)
                    .transition(.scale.combined(with: .opacity))
            } else {
                switch quadrant {
                case .do:
                    Circle().strokeBorder(c, lineWidth: 1.75)
                    RoundedRectangle(cornerRadius: 1.5).fill(c)
                        .frame(width: size * 0.34, height: size * 0.34).rotationEffect(.degrees(45))
                case .plan:
                    Circle().strokeBorder(c, lineWidth: 1.75)
                    Circle().trim(from: 0, to: 0.5).fill(c.opacity(0.28)).padding(3)
                case .delegate:
                    Circle().strokeBorder(c, lineWidth: 1.75)
                    Image(systemName: "arrow.up.right").font(.system(size: size * 0.44, weight: .bold)).foregroundStyle(c)
                case .drop:
                    Circle().strokeBorder(c, style: StrokeStyle(lineWidth: 1.5, dash: [2.5, 2.2]))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A task's glyph as its done toggle. Keeps the `check.<title>` identifier the tests drive.
struct TaskCheck: View {
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    let item: Item
    var size: CGFloat = 17
    let toggle: () -> Void

    var body: some View {
        Button {
            withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { toggle() }
        } label: {
            QuadrantGlyph(quadrant: item.quadrant ?? .drop, done: item.isDone, size: size)
                #if os(iOS)
                .padding(11).contentShape(Rectangle()).padding(-11)
                #else
                .contentShape(Circle())
                #endif
        }
        .buttonStyle(.plain).clickable()
        .accessibilityLabel("Done: \(item.title)")
        .accessibilityValue(item.isDone ? "checked" : "unchecked")
        .accessibilityAddTraits(item.isDone ? .isSelected : [])
        .accessibilityIdentifier("check.\(item.title)")
    }
}

/// `#tag` on a subtle plate. Made with `tag:`, it opens that tag's items where the app provides `openTag`.
struct TagChip: View {
    @Environment(\.openTag) var openTag
    let text: String
    var tag: String? = nil

    init(text: String) { self.text = text }
    init(tag: String) { self.text = "#\(tag)"; self.tag = tag }

    var body: some View {
        if let tag, let openTag {
            Button { openTag(tag) } label: { plate }
                .buttonStyle(.plain).clickable()
                .help("Show everything tagged #\(tag)")
                .accessibilityIdentifier("tagchip.\(tag)")
        } else {
            plate
        }
    }

    var plate: some View {
        Text(text)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Theme.ink2)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Theme.chip, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
    }
}

extension EnvironmentValues {
    /// Opens the items carrying a tag: the Mac's tag screen, the iPhone's pushed tag list.
    @Entry var openTag: (@MainActor (String) -> Void)? = nil
}

/// A time on a quadrant tint, SF Mono.
struct TimeChip: View {
    let text: String
    let quadrant: Quadrant
    var body: some View {
        Text(text)
            .font(.mono(11.5, .medium))
            .foregroundStyle(Theme.q(quadrant))
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Theme.qTint(quadrant), in: RoundedRectangle(cornerRadius: 5))
    }
}

/// A keycap: `⌘K`, `↵`.
struct Keycap: View {
    let text: String
    var active = false
    var body: some View {
        Text(text)
            .font(.mono(10.5, .medium))
            .foregroundStyle(active ? Theme.cobalt : Theme.ink3)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line, lineWidth: 0.75))
    }
}

/// Uppercase section label with a mono count and a hairline: `TO DO 5 ────`.
struct SectionRule: View {
    let title: String
    let count: Int
    let id: String
    var body: some View {
        HStack(spacing: 8) {
            Text(title.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.ink3)
                .accessibilityLabel(title)
                .accessibilityIdentifier("section.\(id)")
            Text("\(count)").font(.mono(11, .medium)).foregroundStyle(Theme.ink3)
                .accessibilityIdentifier("count.\(id)")
            Rectangle().fill(Theme.line).frame(height: 1)
        }
    }
}

/// "Move to Notes" for a text entry, "Move to Library" for a note (see `Item.moveKind`).
func moveLabel(_ kind: Kind) -> String { kind == .note ? "Move to Notes" : "Move to Library" }

/// "1 note", "3 notes".
func counted(_ n: Int, _ one: String, _ many: String? = nil) -> String { "\(n) \(n == 1 ? one : many ?? one + "s")" }

/// What an empty list or pane shows instead of a blank: a symbol, a title and how to fill it.
struct EmptyState: View {
    let icon: String
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 22, weight: .regular)).foregroundStyle(Theme.ink3).padding(.bottom, 2)
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.ink2)
            if let message {
                Text(message).font(.system(size: 12.5)).foregroundStyle(Theme.ink3)
                    .multilineTextAlignment(.center).frame(maxWidth: 260)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("empty")
    }
}

/// One muted line where an empty section's rows would be.
struct EmptyRow: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 12.5)).foregroundStyle(Theme.ink3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10).padding(.vertical, 6)
    }
}

/// The square leading a saved row:a drawn thumbnail for images and video, else the kind's symbol.
struct KindThumb: View {
    let item: Item
    var width: CGFloat = 36
    var height: CGFloat = 34

    var body: some View {
        Group {
            switch item.kind {
            case .image: MediaThumb(item: item, maxSide: max(width, height)) { WhiteboardThumb() }
            case .video: VideoThumb()
            case .link where item.previewImage != nil:
                AsyncImage(url: item.previewImage) { image in
                    image.resizable().scaledToFill()
                } placeholder: { Theme.subtle }
            default:
                let agent = item.capturedByAgent
                Image(systemName: Theme.symbol(item.kind))
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(agent ? Theme.live : Theme.cobalt)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(agent ? Theme.live.opacity(0.12) : Theme.subtle, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct WhiteboardThumb: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.subtle)
            .overlay {
                Canvas { ctx, size in
                    let sx = size.width / 36, sy = size.height / 34
                    func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
                        Path(roundedRect: CGRect(x: x * sx, y: y * sy, width: w * sx, height: h * sy), cornerRadius: 2)
                    }
                    ctx.stroke(r(5, 8, 10, 8), with: .color(Theme.cobalt), lineWidth: 1.3)
                    ctx.stroke(r(21, 6, 11, 8), with: .color(Theme.ink3), lineWidth: 1.2)
                    ctx.stroke(r(21, 19, 11, 8), with: .color(Theme.ink3), lineWidth: 1.2)
                    var a = Path()
                    a.move(to: CGPoint(x: 15 * sx, y: 12 * sy)); a.addLine(to: CGPoint(x: 21 * sx, y: 10 * sy))
                    a.move(to: CGPoint(x: 15 * sx, y: 13 * sy)); a.addLine(to: CGPoint(x: 21 * sx, y: 22 * sy))
                    ctx.stroke(a, with: .color(Theme.ink3), lineWidth: 1)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.75))
    }
}

struct VideoThumb: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1A243B), Color(hex: 0x1B56D6).opacity(0.85)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.92)).frame(width: 16, height: 16)
            Image(systemName: "play.fill").font(.system(size: 7.5, weight: .bold)).foregroundStyle(Color(hex: 0x111522)).offset(x: 0.7)
        }
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

/// A week strip day: weekday, date in mono, a dot when it has blocks.
struct DayCell: View {
    let date: Date
    let selected: Bool
    let busy: Bool
    var body: some View {
        VStack(spacing: 3) {
            Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(selected ? .white.opacity(0.85) : Theme.ink3)
            Text(date.formatted(.dateTime.day())).font(.mono(13.5, .semibold))
                .foregroundStyle(selected ? .white : Theme.ink)
            Circle().fill(busy ? (selected ? Color.white : Theme.cobalt) : .clear).frame(width: 4, height: 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }
}

/// The day's time blocks on an hour grid, with the live now-line. Without `from`/`to` it spans 08:00–18:00,
/// widened to the day's earliest and latest blocks and, today, the current time. Tap a task's block to open the
/// task, a title-only block to rename, resize or delete it; with `canAdd`, tap an empty half hour to add a block.
struct Timeline: View {
    @Environment(NookModel.self) var model
    var from: Int? = nil
    var to: Int? = nil
    var hourHeight: CGFloat = 38
    var compact = true
    var canAdd = false
    var open: (Item) -> Void = { _ in }
    @State var editing: String?

    var body: some View {
        let s = model.snapshot
        let (from, to) = range(s.blocks)
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(from..<to, id: \.self) { h in
                    HStack(alignment: .top, spacing: 8) {
                        Text(hourText(h * 60)).font(.mono(compact ? 10 : 11)).foregroundStyle(Theme.ink3)
                            .frame(width: compact ? 34 : 40, alignment: .leading).offset(y: -5)
                        Rectangle().fill(Theme.line).frame(height: 1)
                    }
                    .frame(height: hourHeight, alignment: .top)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { p in
                guard canAdd else { return }
                let slot = from * 60 + Int(p.y / hourHeight * 2) * 30
                editing = model.addBlock(title: "", start: slot)
            }
            ForEach(s.blocks.filter { $0.endMin > from * 60 && $0.startMin < to * 60 }) { block in
                let item = block.itemId.flatMap { s.blockItems[$0] }
                let h = max(CGFloat(block.endMin - block.startMin) / 60 * hourHeight - 3, 20)
                BlockCard(block: block, item: item, height: h, compact: compact,
                          open: { tap(block, item) }, clear: { model.deleteBlock(block.id) })
                    .clickable()
                    .onTapGesture { tap(block, item) }
                    .popover(isPresented: Binding(get: { editing == block.id }, set: { if !$0 { editing = nil } })) {
                        BlockEditor(block: block).environment(model).presentationCompactAdaptation(.popover)
                    }
                    .padding(.leading, compact ? 42 : 48)
                    .offset(y: CGFloat(block.startMin - from * 60) / 60 * hourHeight + 1)
            }
            if Calendar.current.isDateInToday(model.selectedDate) {
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    let mins = Clock.minutes
                    if mins >= from * 60, mins <= to * 60 {
                        HStack(spacing: 0) {
                            Text(hourText(mins)).font(.mono(9.5, .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 4).padding(.vertical, 1.5)
                                .background(Theme.doFill, in: RoundedRectangle(cornerRadius: 4))
                            Rectangle().fill(Theme.q(.do)).frame(height: 1.5)
                        }
                        .offset(y: CGFloat(mins - from * 60) / 60 * hourHeight - 7)
                        .allowsHitTesting(false)
                        .accessibilityLabel("Now, \(hourText(mins))")
                    }
                }
            }
        }
        .frame(height: CGFloat(to - from) * hourHeight, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("timeline")
        .accessibilityActions {
            if canAdd { Button("Add block") { editing = model.addBlock(title: "", start: (Clock.minutes + 29) / 30 * 30) } }
        }
    }

    func tap(_ block: Block, _ item: Item?) {
        if let item { open(item) } else { editing = block.id }
    }

    /// Whole hours to draw: the given ones, else 08–18 stretched to the blocks and (today) now.
    func range(_ blocks: [Block]) -> (Int, Int) {
        if let from, let to { return (from, to) }
        var lo = blocks.map { $0.startMin / 60 }.min().map { min($0, 8) } ?? 8
        var hi = blocks.map { ($0.endMin + 59) / 60 }.max().map { max($0, 18) } ?? 18
        if Calendar.current.isDateInToday(model.selectedDate) {
            lo = min(lo, Clock.minutes / 60)
            hi = max(hi, Clock.minutes / 60 + 1)
        }
        return (max(0, from ?? lo), min(24, to ?? hi))
    }
}

struct BlockCard: View {
    let block: Block
    let item: Item?
    let height: CGFloat
    let compact: Bool
    var open: () -> Void = {}
    var clear: () -> Void = {}

    var body: some View {
        let q = item?.quadrant
        let accent = q.map(Theme.q) ?? Theme.ink3
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2).fill(accent).frame(width: 3).padding(.vertical, 3).padding(.leading, 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(block.title).font(.system(size: compact ? 11.5 : 13, weight: .semibold))
                    .foregroundStyle(q != nil ? Theme.ink : Theme.ink2).lineLimit(1)
                if height >= 36, let q {
                    Text("\(q.name) · Linked item").font(.system(size: compact ? 10.5 : 11.5)).foregroundStyle(Theme.ink3).lineLimit(1)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            Spacer(minLength: 0)
            if !compact {
                Text("\(hourText(block.startMin))–\(hourText(block.endMin))").font(.mono(11)).foregroundStyle(Theme.ink3).padding(.trailing, 10)
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .background(q.map(Theme.qTint) ?? Theme.subtle, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(hourText(block.startMin)) to \(hourText(block.endMin))")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("block.\(block.title)")
        .accessibilityActions {
            Button("Open", action: open)
            Button("Clear schedule", action: clear)
        }
    }
}

/// A day note or note body laid out as words, mention chips, links and inline image thumbnails, paragraph by paragraph.
struct MentionFlow: View {
    @Environment(NookModel.self) var model
    @Environment(\.openURL) var openURL
    let body_: String
    var size: CGFloat = 12.5
    /// Ticked checklist text: dimmed and struck through.
    var done = false

    init(_ body: String, size: CGFloat = 12.5, done: Bool = false) {
        self.body_ = body
        self.size = size
        self.done = done
    }

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.7) {
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, para in
                FlowLayout(spacing: size * 0.3, lineSpacing: size * 0.42) {
                    ForEach(Array(para.enumerated()), id: \.offset) { _, piece in
                        switch piece {
                        case .word(let w):
                            Text(w).font(.system(size: size)).foregroundStyle(done ? Theme.ink3 : Theme.ink)
                                .strikethrough(done, color: Theme.ink3)
                        case .link(let w, let url):
                            Button { if let u = URL(string: url) { openURL(u) } } label: {
                                Text(w).font(.system(size: size)).foregroundStyle(Theme.cobalt).underline(color: Theme.cobalt.opacity(0.35))
                            }
                            .buttonStyle(.plain).clickable()
                            #if os(macOS)
                            .help(url)
                            #endif
                        case .mention(let title, let id):
                            chip(title: title, id: id)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder func chip(title: String, id: String) -> some View {
        let item = model.item(id)
        Button {
            if let url = URL(string: "nook://item/\(id)") { openURL(url) }
        } label: {
            if let item, item.kind == .image, item.deletedAt == nil {
                InlineImage(item: item)
            } else {
                MentionToken(title: item?.mentionTitle ?? title, kind: MentionKind(item), size: size * 0.9)
            }
        }
        .buttonStyle(.plain).clickable()
    }

    enum Piece { case word(String), mention(String, String), link(String, String) }

    var paragraphs: [[Piece]] {
        body_.components(separatedBy: "\n\n").map { para in
            var out: [Piece] = []
            for inline in NoteMarkdown.inlines(para) {
                switch inline {
                case .text(let t):
                    for w in plainText(t).split(whereSeparator: \.isWhitespace) { out.append(.word(String(w))) }
                case .mention(let title, let id):
                    out.append(.mention(title, id))
                case .link(let text, let url):
                    // A bare URL shows short; a labelled link wraps word by word.
                    if text == url { out.append(.link(shortURL(url), url)) }
                    else { for w in text.split(whereSeparator: \.isWhitespace) { out.append(.link(String(w), url)) } }
                }
            }
            return out
        }
    }
}

/// "github.com/foo/bar" for a bare URL, cut to fit a line.
func shortURL(_ url: String) -> String {
    var s = url
    for p in ["https://", "http://"] where s.hasPrefix(p) { s.removeFirst(p.count) }
    if s.hasPrefix("www.") { s.removeFirst(4) }
    if s.hasSuffix("/") { s.removeLast() }
    return s.count > 42 ? String(s.prefix(41)) + "…" : s
}

/// An image item mentioned in a body, as a thumbnail in the text.
struct InlineImage: View {
    let item: Item

    var body: some View {
        let w = item.meta["width"]?.numberValue ?? 4, h = item.meta["height"]?.numberValue ?? 3
        let height: CGFloat = 150
        let width = min(max(height * CGFloat(w / max(h, 1)), 90), 280)
        MediaThumb(item: item, maxSide: max(width, height)) { WhiteboardThumb() }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
            .padding(.vertical, 3)
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel(item.title.isEmpty ? "Image" : item.title)
            .accessibilityAddTraits([.isImage, .isButton])
            .accessibilityIdentifier("image.\(item.title)")
    }
}

/// Wraps children onto new lines, for mention sentences and chip rows.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(proposal.width ?? .infinity, subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(bounds.width, subviews) {
            var x = bounds.minX
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    func arrange(_ maxWidth: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > maxWidth, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let gap = rows[rows.count - 1].indices.isEmpty ? 0 : spacing
            rows[rows.count - 1].indices.append(i)
            rows[rows.count - 1].width += size.width + gap
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}

/// Markdown body with `nook://item/<id>` mentions as cobalt links.
func mentionText(_ body: String) -> AttributedString {
    let md = body.replacingOccurrences(of: "@[", with: "[")
    var out = (try? AttributedString(markdown: md, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(body)
    for run in out.runs where run.link != nil { out[run.range].foregroundColor = Theme.cobalt }
    return out
}

/// A body as plain text for one-line previews: markdown and mention syntax rendered away.
func plainText(_ body: String) -> String {
    String(mentionText(body).characters).replacingOccurrences(of: "\n", with: " ")
}

func whenText(_ at: Millis, now: Date = Date()) -> String {
    let date = Date(timeIntervalSince1970: Double(at) / 1000)
    let cal = Calendar.current
    if cal.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
    if cal.isDateInYesterday(date) { return "Yesterday" }
    return date.formatted(.dateTime.day().month(.abbreviated))
}

/// The current time. `-nookNow HH:mm` pins a moment of today, so screenshots show the same one.
enum Clock {
    private static let pinned: [Int]? = UserDefaults.standard.string(forKey: "nookNow")
        .map { $0.split(separator: ":").compactMap { Int($0) } }.flatMap { $0.count == 2 ? $0 : nil }

    static var now: Date {
        if let p = pinned, let d = Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: Date()) { return d }
        return Date()
    }

    static var minutes: Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: now)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

func hourText(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

/// "Image · 2.4 MB · full copy", or the site for links, without repeating the kind.
func libraryMeta(_ item: Item) -> String {
    let kind = item.kind.rawValue.capitalized
    let sub = item.subtitle
    if !sub.isEmpty {
        let first = sub.components(separatedBy: " · ").first ?? ""
        return ["Image", "Photo", "Video", "Link", "Text", "Note"].contains(first) ? sub : "\(kind) · \(sub)"
    }
    if let site = item.meta["siteName"]?.stringValue { return "Link · \(site)" }
    if let source = item.meta["source"]?.stringValue { return "\(kind) · from \(source)" }
    return kind
}

extension Date {
    var longDay: String { formatted(.dateTime.weekday(.wide).day().month(.wide)) }
}

extension Item {
    /// Captured by an agent over MCP (`meta.source` names it).
    var capturedByAgent: Bool { (meta["source"]?.stringValue ?? "").contains("MCP") }

    /// The page's card image the server found for a link (`meta.image`).
    var previewImage: URL? { meta["image"]?.stringValue.flatMap(URL.init(string:)) }
    var previewDescription: String? { meta["description"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } }
}

/// A link's page preview: card image and description, as the server fetched them.
struct LinkPreview: View {
    @Environment(\.openURL) var openURL
    let item: Item
    @State var hover = false

    var url: URL? { item.url.flatMap(URL.init(string:)) }
    /// The page's site name, else its host. The title is already above the card.
    var host: String {
        if let name = item.meta["siteName"]?.stringValue, !name.isEmpty { return name }
        return url?.host()?.replacingOccurrences(of: "www.", with: "") ?? item.url ?? ""
    }

    /// A link card: the page's image when it has one, then its site and description. Opens the link.
    var body: some View {
        Button { if let url { openURL(url) } } label: {
            VStack(alignment: .leading, spacing: 0) {
                if let image = item.previewImage {
                    AsyncImage(url: image) { $0.resizable().scaledToFill() } placeholder: { Theme.subtle }
                        .frame(maxWidth: .infinity)
                        .aspectRatio(1.91, contentMode: .fit)
                        .clipped()
                    Rectangle().fill(Theme.line).frame(height: 1)
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 7) {
                        AsyncImage(url: url.flatMap { URL(string: "\($0.scheme ?? "https")://\($0.host() ?? "")/favicon.ico") }) {
                            $0.resizable().scaledToFit()
                        } placeholder: {
                            Image(systemName: "globe").font(.system(size: 11)).foregroundStyle(Theme.ink3)
                        }
                        .frame(width: 14, height: 14)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        Text(host).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink3).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(hover ? Theme.ink2 : Theme.ink3)
                    }
                    if let text = item.previewDescription {
                        Text(text).font(.system(size: 13)).foregroundStyle(Theme.ink2).lineSpacing(2)
                            .lineLimit(3).multilineTextAlignment(.leading)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(hover ? Theme.subtle : Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(hover ? Theme.strongLine : Theme.line, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain).clickable()
        .onHover { hover = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the link")
        .accessibilityIdentifier("detail.preview")
    }
}

extension Item {
    /// A link's own text without lines that only repeat its URL (imports wrote `## <url>`).
    var linkNote: String {
        guard kind == .link, let url else { return body }
        let bare = { (s: String) in s.trimmingCharacters(in: CharacterSet(charactersIn: "# <>").union(.whitespaces)) }
        return body.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { bare(String($0)) != url && bare(String($0)) != url.trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
            .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension NookModel {
    /// Blocks on the selected day still ahead of now.
    var blocksLeft: Int {
        let blocks = snapshot.blocks
        guard Calendar.current.isDateInToday(selectedDate) else { return blocks.count }
        let now = Clock.minutes
        return blocks.filter { $0.endMin > now }.count
    }

    /// Today's block for a task, if one points at it.
    func block(for item: Item) -> Block? { snapshot.blocks.first { $0.itemId == item.id } }

    /// The second line of a task row: its own note, else when it's blocked; plus backlinks.
    func taskMeta(_ item: Item) -> String {
        var parts: [String] = []
        let sub = plainText(item.subtitle)
        let note = sub == item.title ? "" : sub
        if !note.isEmpty { parts.append(note) }
        else if let b = block(for: item) { parts.append("Blocked \(hourText(b.startMin))–\(hourText(b.endMin))") }
        let n = backlinks(item.id).count
        if n > 0, note.isEmpty { parts.append("\(n) backlink\(n == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }

    var openTasks: Int { Quadrant.allCases.reduce(0) { $0 + snapshot.openCount($1) } }

    /// Items a note mentions, in order.
    func mentions(in body: String) -> [Item] {
        var ids: [String] = []
        var rest = Substring(body)
        while let r = rest.range(of: "(nook://item/") {
            let after = rest[r.upperBound...]
            guard let end = after.firstIndex(of: ")") else { break }
            ids.append(String(after[..<end]))
            rest = after[end...]
        }
        return ids.compactMap(item)
    }
}

extension View {
    /// The hand cursor on Mac wherever a click does something. Nothing on iPhone.
    @ViewBuilder func clickable() -> some View {
        #if os(macOS)
        pointerStyle(.link)
        #else
        self
        #endif
    }
}
