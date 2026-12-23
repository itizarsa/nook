import Foundation

/// Where a capture lands: the iPhone capture bar's pills, the Share Extension's pills and the Mac capture HUD.
public enum CaptureDestination: String, Codable, CaseIterable, Sendable {
    case inbox, `do`, plan, today

    public var label: String {
        switch self {
        case .inbox: "Inbox"
        case .do: "Do"
        case .plan: "Plan"
        case .today: "Today"
        }
    }

    /// The quadrant the pill names; Today has none of its own.
    public var quadrant: Quadrant? { self == .do ? .do : self == .plan ? .plan : nil }

    /// The quadrant of the task this destination makes, or nil for a plain Inbox capture. Today is a Do task.
    public var taskQuadrant: Quadrant? { self == .inbox ? nil : quadrant ?? .do }

    /// The toast after a capture.
    public var toast: String {
        switch self {
        case .inbox: "Captured to Inbox"
        case .today: "Added to Today"
        default: "Added to \(label)"
        }
    }
}
