import NookKit
import SwiftUI

/// The Inbox, Do, Plan, Today and Note pills of the iPhone capture bar and the Share Extension. Tapping the selected
/// pill goes back to Inbox. `idPrefix` keeps each screen's test identifiers (`capture.do`, `share.do`).
struct DestinationPills: View {
    @Binding var selection: CaptureDestination
    var idPrefix = "capture"

    var body: some View {
        HStack(spacing: 7) {
            ForEach(CaptureDestination.allCases, id: \.self) { pill($0) }
        }
    }

    func pill(_ d: CaptureDestination) -> some View {
        let on = selection == d
        let color = Self.color(d)
        return Button { withAnimation(Motion.snappy) { selection = on ? .inbox : d } } label: {
            Text(d.label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(on ? (Self.fill(d) == nil ? Theme.surface : .white) : color)
                .padding(.horizontal, 11).frame(height: 30)
                .background(on ? Self.fill(d) ?? color : Theme.subtle, in: Capsule())
        }
        .buttonStyle(.plain).clickable()
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("\(idPrefix).\(d.rawValue)")
    }

    /// The selected pill's ground where white text goes on it; the others are `ink2` under `surface` text.
    static func fill(_ d: CaptureDestination) -> Color? {
        d == .do ? Theme.doFill : d == .plan ? Theme.cobaltFill : nil
    }

    static func color(_ d: CaptureDestination) -> Color {
        d == .do ? Theme.q(.do) : d == .plan ? Theme.cobalt : Theme.ink2
    }
}
