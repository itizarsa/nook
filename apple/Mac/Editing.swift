import AppKit
import NookKit
import SwiftUI

/// A title edited in place. Saves on ↵ and when focus leaves.
struct EditableTitle: View {
    @Environment(NookModel.self) var model
    let item: Item
    var size: CGFloat = 20
    @State var text = ""
    @FocusState var focused: Bool

    var body: some View {
        TextField("Title", text: $text, axis: .vertical)
            .textFieldStyle(.plain)
            .font(.system(size: size, weight: .bold)).tracking(-0.2)
            .foregroundStyle(Theme.ink)
            .focused($focused)
            .onSubmit { save(); focused = false }
            .onChange(of: focused) { if !focused { save() } }
            .onAppear { text = item.displayTitle }
            .onChange(of: item.displayTitle) { if !focused { text = item.displayTitle } }
            .onDisappear { save() }
    }

    func save() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { text = item.displayTitle } else if t != item.displayTitle { model.edit(item.id, title: t, body: item.body) }
    }
}

/// Rendered text that turns into an editor on click. Saves when focus leaves or on esc. Typing `@` offers items to
/// mention (`MentionPicker`); esc closes the suggestions before it ends editing.
struct ClickToEdit<Rendered: View>: View {
    let text: String
    let placeholder: String
    var size: CGFloat = 13.5
    /// The click target and editor fill at least this height, so a click anywhere below the text edits.
    var minHeight: CGFloat = 0
    /// The item being edited, left out of its own mention suggestions.
    var itemID: String? = nil
    /// Text to start editing with, caret at its end: the Checklist button's new item. Cleared once taken.
    var request: Binding<String?> = .constant(nil)
    let save: (String) -> Void
    @ViewBuilder let rendered: Rendered
    @State var editing = false
    @State var draft = ""
    @State var selection: TextSelection?
    @State var picker = MentionPicker()
    @FocusState var focused: Bool

    var body: some View {
        Group {
            if editing {
                TextEditor(text: $draft, selection: $selection)
                    .font(.system(size: size))
                    .foregroundStyle(Theme.ink)
                    .scrollContentBackground(.hidden)
                    .scrollDisabled(true)
                    .frame(minHeight: max(size * 6, minHeight), alignment: .topLeading)
                    .padding(.horizontal, -5)
                    .focused($focused)
                    .onKeyPress(.return) { continueList() }
                    .onExitCommand { if picker.isShown { picker.dismiss() } else { focused = false } }
                    .mentionPicker(picker, text: $draft, selection: $selection, excluding: itemID)
                    .onChange(of: focused) { if !focused { finish() } }
                    .onDisappear { if editing { finish() } }
            } else {
                Group {
                    if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(placeholder).font(.system(size: size)).foregroundStyle(Theme.ink3)
                    } else {
                        rendered
                    }
                }
                .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
                .contentShape(Rectangle())
                .onTapGesture { start() }
                .help("Click to edit")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: request.wrappedValue, initial: true) { _, new in
            guard let new else { return }
            request.wrappedValue = nil
            start(with: new)
        }
    }

    func start(with new: String? = nil) {
        draft = new ?? text
        selection = new.map { TextSelection(insertionPoint: $0.endIndex) }
        editing = true
        DispatchQueue.main.async { focused = true }
    }

    /// Return in a list starts the next item, or ends the list on an empty one.
    func continueList() -> KeyPress.Result {
        guard !picker.isShown, case .selection(let range)? = selection?.indices, range.isEmpty, range.lowerBound <= draft.endIndex,
              let next = NoteMarkdown.continueList(draft, at: draft.distance(from: draft.startIndex, to: range.lowerBound)) else { return .ignored }
        draft = next.body
        selection = TextSelection(insertionPoint: draft.index(draft.startIndex, offsetBy: next.caret))
        return .handled
    }

    func finish() {
        editing = false
        // A checklist item left empty isn't worth keeping.
        if draft.hasSuffix("- [ ] ") { draft = String(draft.dropLast(6)).trimmingCharacters(in: .whitespacesAndNewlines) }
        if draft != text { save(draft) }
    }
}

/// A block's start as a date.
func startDate(_ block: Block, calendar: Calendar = .current) -> Date {
    let p = block.date.split(separator: "-").compactMap { Int($0) }
    let day = p.count == 3 ? calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) : nil
    return (day ?? Date()).addingTimeInterval(TimeInterval(block.startMin * 60))
}

/// "10:00–10:30" today, "Tomorrow 10:00", else "Wed 30 Dec 10:00".
func scheduleText(_ block: Block, calendar: Calendar = .current) -> String {
    let date = startDate(block, calendar: calendar)
    if calendar.isDateInToday(date) { return "\(hourText(block.startMin))–\(hourText(block.endMin))" }
    if calendar.isDateInTomorrow(date) { return "Tomorrow \(hourText(block.startMin))" }
    return "\(date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) \(hourText(block.startMin))"
}

/// An inline field that adds an item on ↵: a quadrant's task, or a task on the selected day.
struct AddField: View {
    let prompt: String
    var id: String
    let add: (String) -> Void
    @State var text = ""
    @FocusState var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus").font(.system(size: 11, weight: .semibold)).foregroundStyle(focused ? Theme.cobalt : Theme.ink3)
                .frame(width: 15)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain).font(.system(size: 13))
                .focused($focused)
                .onSubmit {
                    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty else { return }
                    add(t)
                    text = ""
                    focused = true
                }
                .onExitCommand { text = ""; focused = false }
                .accessibilityIdentifier(id)
        }
        .padding(.horizontal, 10).frame(height: 32)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}
