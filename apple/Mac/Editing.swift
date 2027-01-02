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
    }

    func start() {
        draft = text
        selection = nil
        editing = true
        DispatchQueue.main.async { focused = true }
    }

    func finish() {
        editing = false
        if draft != text { save(draft) }
    }
}

/// The next half hour from now, as the Today pill picks.
func nextHalfHour(_ now: Date = Date(), calendar: Calendar = .current) -> Date {
    let c = calendar.dateComponents([.hour, .minute], from: now)
    let start = ((c.hour ?? 9) * 60 + (c.minute ?? 0) + 29) / 30 * 30
    return calendar.startOfDay(for: now).addingTimeInterval(TimeInterval(start * 60))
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

/// A task's date and time on the plan: a picker when scheduled, else a Schedule button.
struct ScheduleRow: View {
    @Environment(NookModel.self) var model
    let item: Item

    var body: some View {
        let block = model.snapshot.scheduled[item.id]
        HStack(spacing: 8) {
            if let block {
                Image(systemName: "calendar").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink3)
                DatePicker("Scheduled", selection: Binding(
                    get: { startDate(block, calendar: model.calendar) },
                    set: { model.schedule(item.id, at: $0, minutes: block.endMin - block.startMin) }),
                           displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden().datePickerStyle(.compact)
                    .accessibilityIdentifier("detail.schedule.date")
                DurationPicker(minutes: block.endMin - block.startMin) {
                    model.schedule(item.id, at: startDate(block, calendar: model.calendar), minutes: $0)
                }
                Button { model.schedule(item.id, at: nil) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(Theme.ink3)
                }
                .buttonStyle(.plain).clickable()
                .help("Clear schedule")
                .accessibilityLabel("Clear schedule")
                .accessibilityIdentifier("detail.schedule.clear")
            } else {
                Button { model.schedule(item.id, at: nextHalfHour(calendar: model.calendar)) } label: {
                    Label("Add to plan", systemImage: "calendar")
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink2)
                        .padding(.horizontal, 9).frame(height: 26)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.75))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).clickable()
                .help("Put it on today's plan at the next free half hour, then change the date and time")
                .accessibilityIdentifier("detail.schedule")
            }
        }
    }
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
