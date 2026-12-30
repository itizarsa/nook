import Foundation

/// Where a capture lands: the iPhone capture bar's pills, the Share Extension's pills and the Mac capture HUD.
public enum CaptureDestination: String, Codable, CaseIterable, Sendable {
    case inbox, `do`, plan, today, note

    public var label: String {
        switch self {
        case .inbox: "Inbox"
        case .do: "Do"
        case .plan: "Plan"
        case .today: "Today"
        case .note: "Note"
        }
    }

    /// The quadrant the pill names; Today and Note have none of their own.
    public var quadrant: Quadrant? { self == .do ? .do : self == .plan ? .plan : nil }

    /// The quadrant of the task this destination makes, or nil when it makes no task (Inbox, Note). Today is a Do task.
    public var taskQuadrant: Quadrant? { self == .inbox || self == .note ? nil : quadrant ?? .do }

    /// The toast after a capture.
    public var toast: String {
        switch self {
        case .inbox: "Captured to Inbox"
        case .today: "Added to Today"
        case .note: "Added to Notes"
        default: "Added to \(label)"
        }
    }
}
