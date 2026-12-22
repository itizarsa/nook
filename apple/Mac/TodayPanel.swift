import NookKit
import SwiftUI

/// The Inbox's inspector: week strip, today's blocks, day note.
struct TodayPanel: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Calendar.current.isDateInToday(model.selectedDate) ? "Today" : model.selectedDate.formatted(.dateTime.weekday(.wide)))
                        .font(.system(size: 14.5, weight: .semibold)).foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("\(model.blocksLeft) blocks left").font(.mono(11.5)).foregroundStyle(Theme.ink3)
                        .accessibilityIdentifier("today.left")
                }
                .padding(.bottom, 12)
                WeekStrip().padding(.bottom, 14)
                Timeline(hourHeight: 38, compact: true) { open($0) }.padding(.bottom, 14)
                Rectangle().fill(Theme.line).frame(height: 1).padding(.bottom, 12)
                Text("DAY NOTE").font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.ink3).padding(.bottom, 7)
                DayNoteBody(size: 12.5)
            }
            .padding(18)
        }
        .accessibilityIdentifier("today-panel")
    }

    func open(_ item: Item) {
        withAnimation(Motion.snappy) { ui.selection = item.id }
    }
}

struct DayNoteBody: View {
    @Environment(NookModel.self) var model
    var size: CGFloat
    var body: some View {
        if let note = model.snapshot.dayNote {
            MentionFlow(note.body, size: size)
        } else {
            Text("Nothing written for this day.").font(.system(size: size)).foregroundStyle(Theme.ink3)
        }
    }
}

/// Compact Mon–Sun cells; the selected day in cobalt.
struct WeekStrip: View {
    @Environment(NookModel.self) var model
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Namespace var ns

    var body: some View {
        let busy = model.snapshot.busyDates
        HStack(spacing: 4) {
            ForEach(model.weekDates, id: \.self) { date in
                let on = Calendar.current.isDate(date, inSameDayAs: model.selectedDate)
                Button { withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { model.selectedDate = date } } label: {
                    DayCell(date: date, selected: on, busy: busy.contains(dayString(date)))
                        .background {
                            if on { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.cobalt).matchedGeometryEffect(id: "day", in: ns) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month()))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// An Inbox item's detail, in place of the Today panel.
struct DetailPanel: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button { withAnimation(Motion.snappy) { ui.selection = nil } } label: {
                    Label("Today", systemImage: "chevron.left").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink3)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("detail.back")

                if item.kind == .image {
                    WhiteboardThumb().frame(height: 180)
                } else if item.kind == .video {
                    VideoThumb().frame(height: 180)
                }
                HStack(alignment: .top, spacing: 10) {
                    if item.kind == .task { TaskCheck(item: item, size: 18) { model.toggleDone(item) }.padding(.top, 2) }
                    Text(item.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 6) {
                    if let b = model.block(for: item), let q = item.quadrant {
                        TimeChip(text: "\(hourText(b.startMin))–\(hourText(b.endMin))", quadrant: q)
                    }
                    if item.kind != .task { TagChip(text: item.kind.rawValue.capitalized) }
                    ForEach(item.tags, id: \.self) { TagChip(text: "#\($0)") }
                }
                if let url = item.url, let link = URL(string: url) {
                    Link(destination: link) { Label(link.host() ?? url, systemImage: "link") }.font(.system(size: 13)).tint(Theme.cobalt)
                }
                if !item.body.isEmpty {
                    Text(mentionText(item.body)).font(.system(size: 13.5)).foregroundStyle(Theme.ink2).lineSpacing(4).textSelection(.enabled)
                }
                if item.kind == .task {
                    QuadrantPicker(item: item).padding(.top, 4)
                }
                let backlinks = model.backlinks(item.id)
                if !backlinks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("MENTIONED IN").font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.ink3)
                        ForEach(backlinks) { from in
                            LinkedCard(title: from.day.map { "Day note · \($0)" } ?? from.title, sub: plainText(from.body), icon: "doc.text", color: Theme.ink2)
                        }
                    }
                    .padding(.top, 14)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("detail-panel")
    }
}

/// Four glyph buttons that move a task between quadrants.
struct QuadrantPicker: View {
    @Environment(NookModel.self) var model
    let item: Item
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Quadrant.allCases, id: \.self) { q in
                let on = item.quadrant == q
                Button { withAnimation(Motion.land) { model.setQuadrant(item.id, q) } } label: {
                    HStack(spacing: 5) {
                        QuadrantGlyph(quadrant: q, size: 11)
                        Text(q.name).font(.system(size: 12, weight: on ? .semibold : .medium)).foregroundStyle(on ? Theme.q(q) : Theme.ink2)
                    }
                    .padding(.horizontal, 9).frame(height: 26)
                    .background(on ? Theme.qTint(q) : Theme.surface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(on ? Theme.q(q).opacity(0.4) : Theme.line, lineWidth: 0.75))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("detail.quadrant.\(q.rawValue)")
            }
        }
    }
}

struct LinkedCard: View {
    let title: String
    let sub: String
    let icon: String
    let color: Color
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(color)
                .frame(width: 28, height: 28).background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                Text(sub).font(.system(size: 11.5)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(Theme.ink3)
        }
        .padding(10)
        .background(Theme.inspector, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
    }
}
