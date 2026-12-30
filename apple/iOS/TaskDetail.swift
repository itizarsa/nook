import NookKit
import SwiftUI

/// A pushed task, as the Mac's detail panel shows it: tick, title and note (edited in place, saved when focus
/// leaves), quadrant, a date and time on the plan, and what mentions it.
struct TaskDetailScreen: View {
    @Environment(NookModel.self) var model
    @Environment(Toaster.self) var toaster
    @Environment(\.dismiss) var dismiss
    let id: String

    @State var title = ""
    @State var note = ""
    @State var picker = MentionPicker()
    @State var selection: TextSelection?
    @State var loaded = false
    @FocusState var field: Field?

    enum Field { case title, note }

    var body: some View {
        // Reading the snapshot re-renders this screen after every write or sync.
        let _ = model.snapshot.matrix
        let _ = model.snapshot.scheduled
        if let item = model.item(id), item.deletedAt == nil {
            content(item)
        } else {
            ContentUnavailableView("Deleted", systemImage: "trash").background(Theme.canvas)
        }
    }

    func content(_ item: Item) -> some View {
        let backlinks = model.backlinks(item.id)
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    TaskCheck(item: item, size: 22) { model.toggleDone(item) }.padding(.top, 4)
                    TextField("Title", text: $title, axis: .vertical)
                        .font(.system(size: 24, weight: .bold)).tracking(-0.4)
                        .foregroundStyle(item.isDone ? Theme.ink3 : Theme.ink)
                        .focused($field, equals: .title)
                        .submitLabel(.done)
                        .onSubmit { field = nil }
                        .accessibilityIdentifier("detail.title")
                }
                TextField("Add a note", text: $note, selection: $selection, axis: .vertical)
                    .font(.system(size: 15)).foregroundStyle(Theme.ink2).lineSpacing(4)
                    .lineLimit(1...12)
                    .focused($field, equals: .note)
                    .accessibilityIdentifier("detail.note")
                    .mentionPicker(picker, text: $note, selection: $selection, excluding: item.id)
                if !item.tags.isEmpty {
                    FlowLayout(spacing: 6, lineSpacing: 6) { ForEach(item.tags, id: \.self) { TagChip(tag: $0) } }
                }
                VStack(alignment: .leading, spacing: 8) {
                    label("Quadrant")
                    PhoneQuadrantPicker(item: item)
                }
                VStack(alignment: .leading, spacing: 8) {
                    label("Scheduled")
                    PhoneScheduleRow(item: item)
                }
                if !backlinks.isEmpty {
                    Rectangle().fill(Theme.line).frame(height: 1).padding(.top, 4)
                    GroupLabel(title: "Mentioned in", count: backlinks.count, id: "detail.backlinks")
                    BacklinkList(backlinks: backlinks)
                }
            }
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.surface)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if field != nil {
                    Button("Done") { field = nil }.fontWeight(.semibold).accessibilityIdentifier("detail.done")
                }
                Menu {
                    Button("Copy Text", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = item.body.isEmpty ? item.title : "\(item.title)\n\n\(item.body)"
                        toaster.show("Copied")
                    }
                    if item.inboxAt != nil {
                        Button("Move out of Inbox", systemImage: "tray.and.arrow.up") { model.file(item.id); toaster.show("Moved out of Inbox") }
                    }
                    // No confirmation: the toast's Undo brings it back.
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        dismiss()
                        model.delete(item.id)
                        toaster.showDeleted("Deleted", model: model)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("More")
                .accessibilityIdentifier("detail.more")
            }
        }
        .onAppear {
            guard !loaded else { return }
            title = item.title
            note = item.body
            loaded = true
        }
        // Saves when focus leaves a field, and when the screen goes.
        .onChange(of: field) { old, _ in if old != nil { save() } }
        .onDisappear { save() }
        .accessibilityIdentifier("taskDetail")
    }

    func label(_ text: String) -> some View {
        Text(text.uppercased()).font(.mono(11, .semibold)).foregroundStyle(Theme.ink3)
    }

    func save() {
        guard loaded, let item = model.item(id), item.deletedAt == nil else { return }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { title = item.title; return }
        if t != item.title || n != item.body { model.edit(item.id, title: t, body: n) }
    }
}

/// Four quadrant buttons, the selected one tinted.
struct PhoneQuadrantPicker: View {
    @Environment(NookModel.self) var model
    let item: Item

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Quadrant.allCases, id: \.self) { q in
                let on = item.quadrant == q
                Button { withAnimation(Motion.land) { model.setQuadrant(item.id, q) } } label: {
                    VStack(spacing: 5) {
                        QuadrantGlyph(quadrant: q, size: 15)
                        Text(q.name).font(.system(size: 13, weight: on ? .semibold : .medium)).foregroundStyle(on ? Theme.q(q) : Theme.ink2)
                    }
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(on ? Theme.qTint(q) : Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(on ? Theme.q(q).opacity(0.45) : Theme.line, lineWidth: on ? 1.2 : 0.75))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("detail.quadrant.\(q.rawValue)")
            }
        }
        .sensoryFeedback(.selection, trigger: item.quadrant)
    }
}

/// The task's next block as a date and time, or a button that puts it on today's plan at the next free half hour.
struct PhoneScheduleRow: View {
    @Environment(NookModel.self) var model
    let item: Item

    var body: some View {
        if let block = model.snapshot.scheduled[item.id] {
            HStack(spacing: 8) {
                DatePicker("Scheduled", selection: Binding(
                    get: { blockStart(block, calendar: model.calendar) },
                    set: { model.schedule(item.id, at: $0, minutes: block.endMin - block.startMin) }),
                           displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .accessibilityIdentifier("detail.schedule.date")
                Spacer(minLength: 0)
                Button { model.schedule(item.id, at: nil) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 20)).foregroundStyle(Theme.ink3)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear schedule")
                .accessibilityIdentifier("detail.schedule.clear")
            }
        } else {
            Button { model.schedule(item.id, at: nextHalfHour(calendar: model.calendar)) } label: {
                Label("Schedule", systemImage: "calendar")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.ink2)
                    .padding(.horizontal, 14).frame(height: 36)
                    .background(Theme.subtle, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Puts it on today's plan at the next free half hour, then pick the date and time")
            .accessibilityIdentifier("detail.schedule")
        }
    }
}

/// A block's start as a date.
func blockStart(_ block: Block, calendar: Calendar = .current) -> Date {
    let p = block.date.split(separator: "-").compactMap { Int($0) }
    let day = p.count == 3 ? calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) : nil
    return (day ?? Date()).addingTimeInterval(TimeInterval(block.startMin * 60))
}
