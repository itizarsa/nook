import NookKit
import SwiftUI

/// Right-hand panel in the Inbox: date strip, time blocks, day note.
struct TodayPanel: View {
    @Environment(NookModel.self) var model

    var body: some View {
        let s = model.snapshot
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Today").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
                Text("\(model.selectedDate.longDay) · \(blocksLeft(s.blocks)) blocks left")
                    .font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Theme.ink3).padding(.top, 2)
                DateStrip().padding(.vertical, 14)
                BlockGrid(from: 8, to: 18, hourHeight: 44)
                DayNote(note: s.dayNote).padding(.top, 18)
            }
            .padding(.horizontal, 20).padding(.vertical, 22)
        }
        .accessibilityIdentifier("today-panel")
    }

    func blocksLeft(_ blocks: [Block]) -> Int {
        guard Calendar.current.isDateInToday(model.selectedDate) else { return blocks.count }
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let now = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return blocks.filter { $0.endMin > now }.count
    }
}

struct DateStrip: View {
    @Environment(NookModel.self) var model

    var body: some View {
        let busy = model.snapshot.busyDates
        HStack(spacing: 4) {
            ForEach(model.weekDates, id: \.self) { date in
                let current = Calendar.current.isDate(date, inSameDayAs: model.selectedDate)
                Button { model.selectedDate = date } label: {
                    VStack(spacing: 2) {
                        Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: 11.5, weight: .medium))
                        Text(date.formatted(.dateTime.day())).font(.system(size: 15, weight: .semibold).monospacedDigit())
                        Circle().fill(busy.contains(dayString(date)) ? (current ? Theme.panel : Theme.doBase) : .clear)
                            .frame(width: 4, height: 4)
                    }
                    .foregroundStyle(current ? Theme.panel : Theme.ink3)
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(current ? Theme.ink : .clear, in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(current ? .isSelected : [])
            }
        }
    }
}

struct BlockGrid: View {
    @Environment(NookModel.self) var model
    let from: Int
    let to: Int
    let hourHeight: CGFloat

    var body: some View {
        let s = model.snapshot
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(from..<to, id: \.self) { h in
                    HStack(alignment: .top, spacing: 8) {
                        Text(hourText(h * 60)).font(.system(size: 11).monospacedDigit()).foregroundStyle(Theme.ink3)
                            .frame(width: 34, alignment: .leading).offset(y: -6)
                        Rectangle().fill(Theme.line).frame(height: 1)
                    }
                    .frame(height: hourHeight, alignment: .top)
                }
            }
            ForEach(s.blocks.filter { $0.startMin >= from * 60 && $0.endMin <= to * 60 }) { block in
                let item = block.itemId.flatMap { s.blockItems[$0] }
                BlockView(block: block, item: item, height: CGFloat(block.endMin - block.startMin) / 60 * hourHeight - 3)
                    .padding(.leading, 42)
                    .offset(y: CGFloat(block.startMin - from * 60) / 60 * hourHeight + 1)
            }
            if Calendar.current.isDateInToday(model.selectedDate) {
                let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
                let mins = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                if mins >= from * 60, mins <= to * 60 {
                    HStack(spacing: 0) {
                        Circle().fill(Theme.doBase).frame(width: 7, height: 7)
                        Rectangle().fill(Theme.doBase).frame(height: 1.5)
                    }
                    .padding(.leading, 38)
                    .offset(y: CGFloat(mins - from * 60) / 60 * hourHeight - 3.5)
                }
            }
        }
        .frame(height: CGFloat(to - from) * hourHeight, alignment: .top)
    }
}

struct BlockView: View {
    @Environment(UIState.self) var ui
    let block: Block
    let item: Item?
    let height: CGFloat

    var body: some View {
        let (fg, bg, sub) = style
        VStack(alignment: .leading, spacing: 1) {
            Text(block.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
            if height >= 42, let sub { Text(sub).font(.system(size: 11.5)).opacity(0.85).lineLimit(1) }
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 9).padding(.vertical, height >= 42 ? 5 : 2)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .background(bg, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(fg.opacity(0.12)))
        .onTapGesture { if let item, item.kind != .question { ui.selection = item.id } }
    }

    var style: (Color, Color, String?) {
        guard let item else { return (Theme.ink2, Theme.panel2, nil) }
        if item.kind == .question { return (Theme.agentInk, Theme.agentTint, "Agents") }
        if let q = item.quadrant { return (Theme.qInk(q), Theme.qTint(q), q.name) }
        return (Theme.ink2, Theme.panel2, nil)
    }
}

struct DayNote: View {
    let note: Item?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Day note").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.ink2)
            if let note {
                Text(mentionText(note.body)).font(.system(size: 13.5)).foregroundStyle(Theme.ink).lineSpacing(5)
                    .tint(Theme.planBase)
                    .textSelection(.enabled)
            } else {
                Text("Nothing written for this day.").font(.system(size: 13.5)).foregroundStyle(Theme.ink3)
            }
        }
        .padding(.top, 16)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

/// An Inbox item's detail, swapped in for the Today panel.
struct DetailPanel: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button { ui.selection = nil } label: {
                    Label("Today", systemImage: "chevron.left").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink3)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("detail.back")

                if [.image, .video].contains(item.kind) {
                    RoundedRectangle(cornerRadius: 12).fill(Theme.panel3).frame(height: 190)
                        .overlay(Image(systemName: Theme.symbol(item.kind)).font(.system(size: 34)).foregroundStyle(Theme.ink3))
                }
                if item.kind == .task {
                    HStack(alignment: .top, spacing: 10) {
                        RingCheck(item: item) { model.toggleDone(item) }.padding(.top, 2)
                        Text(item.title).font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.ink)
                    }
                } else {
                    Text(item.title).font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.ink)
                }
                HStack(spacing: 6) {
                    if let q = item.quadrant { TagChip(text: q.name, quadrant: q) } else { TagChip(text: item.kind.rawValue) }
                    ForEach(item.tags, id: \.self) { TagChip(text: "#\($0)") }
                }
                if let url = item.url, let link = URL(string: url) {
                    Link(destination: link) { Label(link.host() ?? url, systemImage: "link") }.font(.system(size: 13.5))
                }
                if !item.body.isEmpty {
                    Text(mentionText(item.body)).font(.system(size: 14)).foregroundStyle(Theme.ink2).lineSpacing(4)
                }
                if item.kind == .task {
                    Picker("Quadrant", selection: Binding(get: { item.quadrant ?? .do }, set: { model.setQuadrant(item.id, $0) })) {
                        ForEach(Quadrant.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                }
                let backlinks = model.backlinks(item.id)
                if !backlinks.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Mentioned in").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.ink2)
                        ForEach(backlinks) { from in
                            HStack(spacing: 12) {
                                KindWell(kind: .note)
                                RowText(title: from.day.map { "Day note · \($0)" } ?? from.title, sub: String(from.body.prefix(80)))
                            }
                        }
                    }
                    .padding(.top, 14)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("detail-panel")
    }
}
