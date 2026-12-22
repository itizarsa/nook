import NookKit
import SwiftUI

/// DESIGN.md tokens.
enum Theme {
    static let ground = Color(hex: 0x121214)
    static let rail2 = Color(hex: 0x222226)
    static let railLine = Color(hex: 0x2B2B30)
    static let chromeText = Color(hex: 0xECECEF)
    static let chromeDim = Color(hex: 0xA3A3AD)
    static let chromeFaint = Color(hex: 0x9A9AA5)
    static let chromeActive = Color(hex: 0x2A2A30)
    static let panel = Color.white
    static let panel2 = Color(hex: 0xF6F6F8)
    static let panel3 = Color(hex: 0xEEEEF1)
    static let line = Color(hex: 0xE6E6EA)
    static let ink = Color(hex: 0x18181B)
    static let ink2 = Color(hex: 0x52525B)
    static let ink3 = Color(hex: 0x71717A)
    static let selectTint = Color(hex: 0xEEF1FB)
    static let agentInk = Color(hex: 0x5B3FE0)
    static let agentTint = Color(hex: 0xF1EDFF)
    static let agentOnDark = Color(hex: 0xB9A7FF)
    static let ok = Color(hex: 0x2F9E6A)
    static let live = Color(hex: 0x3CCF8E)
    static let iosGround = Color(hex: 0xF2F2F7)
    static let iosCardDark = Color(hex: 0x1C1C1E)
    static let iosControlDark = Color(hex: 0x2C2C2E)
    static let iosSecondary = Color(hex: 0x6C6C72)
    static let doBase = Color(hex: 0xE5484D)
    static let planBase = Color(hex: 0x3E63DD)

    static func qBase(_ q: Quadrant) -> Color {
        switch q {
        case .do: Color(hex: 0xE5484D)
        case .plan: Color(hex: 0x3E63DD)
        case .delegate: Color(hex: 0xB97C08)
        case .drop: Color(hex: 0x7C7E8A)
        }
    }

    static func qInk(_ q: Quadrant) -> Color {
        switch q {
        case .do: Color(hex: 0xC4282D)
        case .plan: Color(hex: 0x2F4FC0)
        case .delegate: Color(hex: 0x8A5D00)
        case .drop: Color(hex: 0x5E606B)
        }
    }

    static func qTint(_ q: Quadrant) -> Color {
        switch q {
        case .do: Color(hex: 0xFDECEC)
        case .plan: Color(hex: 0xECF0FD)
        case .delegate: Color(hex: 0xFDF3DF)
        case .drop: Color(hex: 0xF0F0F3)
        }
    }

    static func symbol(_ kind: Kind) -> String {
        switch kind {
        case .note: "doc.text"
        case .task: "checkmark.circle"
        case .link: "link"
        case .image: "photo"
        case .video: "play.rectangle"
        case .text: "text.alignleft"
        case .question: "sparkles"
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Quadrant-coloured ring checkbox (DESIGN.md "The Ring Rule").
struct RingCheck: View {
    let item: Item
    var size: CGFloat = 20
    let toggle: () -> Void

    var body: some View {
        let color = Theme.qBase(item.quadrant ?? .drop)
        Button(action: toggle) {
            ZStack {
                Circle().strokeBorder(color, lineWidth: 2)
                if item.isDone {
                    Circle().fill(color)
                    Image(systemName: "checkmark").font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Done: \(item.title)")
        .accessibilityValue(item.isDone ? "checked" : "unchecked")
        .accessibilityAddTraits(item.isDone ? .isSelected : [])
        .accessibilityIdentifier("check.\(item.title)")
    }
}

/// A tag chip: neutral or quadrant tinted.
struct TagChip: View {
    let text: String
    var quadrant: Quadrant?

    var body: some View {
        Text(text)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(quadrant.map(Theme.qInk) ?? Theme.ink2)
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(quadrant.map(Theme.qTint) ?? Theme.panel3, in: RoundedRectangle(cornerRadius: 6))
    }
}

/// Wraps children onto new lines, for sentences with inline pills and choice rows.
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

/// Markdown body with `nook://item/<id>` mentions as links.
func mentionText(_ body: String) -> AttributedString {
    let md = body.replacingOccurrences(of: "@[", with: "[")
    return (try? AttributedString(markdown: md, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(body)
}

func waitText(_ createdAt: Millis, now: Date = Date()) -> String {
    let mins = max(0, Int((now.timeIntervalSince1970 * 1000 - Double(createdAt)) / 60_000))
    if mins < 60 { return "\(mins)m" }
    if mins < 24 * 60 { return "\(mins / 60)h" }
    return "\(mins / (24 * 60))d"
}

func whenText(_ at: Millis, now: Date = Date()) -> String {
    let date = Date(timeIntervalSince1970: Double(at) / 1000)
    let cal = Calendar.current
    if cal.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
    if cal.isDateInYesterday(date) { return "Yesterday" }
    return date.formatted(.dateTime.day().month(.abbreviated))
}

func hourText(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

extension Date {
    var longDay: String { formatted(.dateTime.weekday(.wide).day().month(.wide)) }
}

struct KindWell: View {
    let kind: Kind
    var size: CGFloat = 32
    var body: some View {
        Image(systemName: Theme.symbol(kind))
            .font(.system(size: size * 0.45))
            .foregroundStyle(kind == .question ? Theme.agentInk : Theme.ink2)
            .frame(width: size, height: size)
            .background(kind == .question ? Theme.agentTint : Theme.panel3, in: RoundedRectangle(cornerRadius: 9))
    }
}
