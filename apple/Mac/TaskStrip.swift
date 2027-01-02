import NookKit
import SwiftUI

/// The strip under a task: quadrant, schedule, tags and checklist. What's set is a filled chip showing its value; what
/// isn't is a quiet word.
struct TaskStrip: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item
    /// The next block's length, before there is one.
    @State var length = 30
    @State var picking = false
    @State var quadrantAnchor = ScreenAnchor.Holder()
    @State var scheduleAnchor = ScreenAnchor.Holder()

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            FlowLayout(spacing: 6, lineSpacing: 6) {
                quadrant
                schedule
                TagChips(item: item, icon: "tag").id(item.id)
                if item.checklistText == nil {
                    StripButton(icon: "checklist", title: "Checklist", id: "detail.checklist") {
                        ui.noteDraft = (item.id, NoteMarkdown.addingCheck(item.body))
                    }
                }
            }
            if let progress = item.checklistText {
                Text(progress).font(.system(size: 12.5)).monospacedDigit().foregroundStyle(Theme.ink3).fixedSize()
                    .accessibilityIdentifier("detail.progress")
            }
        }
        .padding(.leading, 10).padding(.trailing, 16).padding(.vertical, 10)
        .background(Theme.inspector)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task-strip")
    }

    // MARK: Quadrant

    var quadrant: some View {
        let q = item.quadrant ?? .drop
        return Button { MenuPanel.shared.show([quadrantEntries], under: quadrantAnchor) } label: {
            HStack(spacing: 6) {
                QuadrantGlyph(quadrant: q, size: 13)
                Text(q.name)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.q(q))
            .padding(.horizontal, 9).frame(height: 28)
            .background(Theme.qTint(q), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .background(ScreenAnchor(holder: quadrantAnchor))
        .help("Move to another quadrant (⌘1–4)")
        .accessibilityLabel("Quadrant")
        .accessibilityValue(q.name)
        .accessibilityIdentifier("detail.quadrant")
    }

    var quadrantEntries: [MenuEntry] {
        Quadrant.allCases.enumerated().map { i, q in
            MenuEntry(title: q.name, icon: "circle", shortcut: "⌘\(i + 1)", quadrant: q, checked: q == item.quadrant) { move(to: q) }
        }
    }

    func move(to q: Quadrant) { withAnimation(Motion.land) { model.setQuadrant(item.id, q) } }

    // MARK: Schedule

    @ViewBuilder var schedule: some View {
        let block = model.snapshot.scheduled[item.id]
        Group {
            if let block {
                HStack(spacing: 2) {
                    Button { showSchedule(block) } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "calendar").font(.system(size: 11.5, weight: .medium))
                            Text(dayName(block))
                            Text("\(hourText(block.startMin))–\(hourText(block.endMin))").font(.mono(12, .medium))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).clickable()
                    .accessibilityIdentifier("detail.schedule")
                    Button { model.schedule(item.id, at: nil) } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.ink2)
                            .frame(width: 20, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).clickable()
                    .help("Clear schedule")
                    .accessibilityLabel("Clear schedule")
                    .accessibilityIdentifier("detail.schedule.clear")
                }
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink)
                .padding(.leading, 9).padding(.trailing, 3).frame(height: 28)
                .background(Theme.chip, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            } else {
                StripButton(icon: "calendar", title: "Schedule", id: "detail.schedule") { showSchedule(nil) }
            }
        }
        .background(ScreenAnchor(holder: scheduleAnchor))
        .popover(isPresented: $picking, arrowEdge: .bottom) { picker }
    }

    func dayName(_ block: Block) -> String {
        let date = startDate(block, calendar: model.calendar)
        if model.calendar.isDate(date, inSameDayAs: Clock.now) { return "Today" }
        if model.calendar.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    func showSchedule(_ block: Block?) {
        MenuPanel.shared.show(scheduleSections(block), under: scheduleAnchor)
    }

    func scheduleSections(_ block: Block?) -> [[MenuEntry]] {
        let cal = model.calendar, now = Clock.now
        let minutes = block.map { $0.endMin - $0.startMin } ?? length
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now
        let monday = cal.nextDate(after: now, matching: DateComponents(weekday: 2), matchingPolicy: .nextTime) ?? now
        var days = [("Today, next free slot", "sun.max", now), ("Tomorrow", "sunrise", tomorrow)]
        if !cal.isDate(monday, inSameDayAs: tomorrow) { days.append(("Monday", "calendar", monday)) }
        let slots = days.compactMap { title, icon, day -> MenuEntry? in
            // A day with no room left has no row.
            guard let at = model.freeSlot(on: day, now: now, minutes: minutes, for: item.id) else { return nil }
            return MenuEntry(title: title, icon: icon, shortcut: hourText(cal.component(.hour, from: at) * 60 + cal.component(.minute, from: at))) {
                model.schedule(item.id, at: at, minutes: minutes)
            }
        }
        let own = [
            MenuEntry(title: "Pick a date and time", icon: "calendar.badge.clock") { picking = true },
            MenuEntry(title: "Length", icon: "timer", shortcut: DurationPicker.label(minutes)) {
                MenuPanel.shared.show([lengths(minutes, block)], under: scheduleAnchor)
            },
        ]
        return [slots, own]
    }

    func lengths(_ minutes: Int, _ block: Block?) -> [MenuEntry] {
        DurationPicker.choices.map { m in
            MenuEntry(title: DurationPicker.label(m), icon: "timer", checked: m == minutes) {
                length = m
                if let block { model.schedule(item.id, at: startDate(block, calendar: model.calendar), minutes: m) }
            }
        }
    }

    /// Changes land as they're made, as the chip shows.
    var picker: some View {
        let block = model.snapshot.scheduled[item.id]
        let minutes = block.map { $0.endMin - $0.startMin } ?? length
        let start = block.map { startDate($0, calendar: model.calendar) }
            ?? model.freeSlot(on: Clock.now, now: Clock.now, minutes: minutes, for: item.id) ?? Clock.now
        let date = Binding(get: { start }, set: { model.schedule(item.id, at: $0, minutes: minutes) })
        return VStack(alignment: .leading, spacing: 12) {
            DatePicker("Date", selection: date, displayedComponents: .date).datePickerStyle(.graphical).labelsHidden()
                .accessibilityIdentifier("detail.schedule.date")
            HStack(spacing: 10) {
                DatePicker("Time", selection: date, displayedComponents: .hourAndMinute).labelsHidden()
                DurationPicker(minutes: minutes) { m in length = m; model.schedule(item.id, at: start, minutes: m) }
                Spacer(minLength: 0)
                Button("Done") {
                    if block == nil { model.schedule(item.id, at: start, minutes: minutes) }
                    picking = false
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
    }
}

/// An unset value on the task strip: a symbol and a quiet word.
struct StripButton: View {
    let icon: String
    let title: String
    let id: String
    let action: () -> Void
    @State var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11.5, weight: .medium))
                Text(title).font(.system(size: 12.5, weight: .medium))
            }
            .foregroundStyle(hover ? Theme.ink : Theme.ink2)
            .padding(.horizontal, 8).frame(height: 28)
            .background(hover ? Theme.chip : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .onHover { hover = $0 }
        .accessibilityIdentifier(id)
    }
}
