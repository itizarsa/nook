import AppIntents
import NookKit

/// The capture bar's pills, for Shortcuts.
enum CaptureTarget: String, AppEnum {
    case inbox, `do`, plan, today, note

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Destination"
    static let caseDisplayRepresentations: [CaptureTarget: DisplayRepresentation] = [
        .inbox: "Inbox", .do: "Do", .plan: "Plan", .today: "Today", .note: "Note",
    ]

    var destination: CaptureDestination { CaptureDestination(rawValue: rawValue) ?? .inbox }
}

/// "Capture to Nook" in Shortcuts and Siri. It runs in the app's process (in the background, without opening the
/// app) and captures through `AppModel.shared`, the model the screens use, so it lands exactly as the capture bar
/// would put it and syncs on the model's next pass. App Intents in the app target need no extension, so Nook keeps
/// its one extension.
struct CaptureIntent: AppIntent {
    static let title: LocalizedStringResource = "Capture to Nook"
    static let description = IntentDescription("Adds text to the Inbox, a Do, Plan or Today task, or a note in Notes.")
    static let openAppWhenRun = false

    @Parameter(title: "Text", inputOptions: String.IntentInputOptions(multiline: true))
    var text: String

    @Parameter(title: "Destination", default: .inbox)
    var destination: CaptureTarget

    static var parameterSummary: some ParameterSummary {
        Summary("Capture \(\.$text) to \(\.$destination)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw $text.needsValueError("What should Nook capture?") }
        AppModel.shared.capture(t, to: destination.destination)
        return .result(dialog: IntentDialog(stringLiteral: destination.destination.toast))
    }
}

struct NookShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CaptureIntent(),
            phrases: [
                "Capture to \(.applicationName)",
                "Add to \(.applicationName)",
                "Add to \(\.$destination) in \(.applicationName)",
            ],
            shortTitle: "Capture",
            systemImageName: "tray.and.arrow.down"
        )
    }
}
