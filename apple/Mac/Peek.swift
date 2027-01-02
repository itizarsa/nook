import NookKit
import SwiftUI

// MARK: Peek sheet

/// The open item over the dimmed list. Its bar holds only what every item has, in fixed places: ↑/↓ through the list on
/// the left; move out, delete and more, then expand to a full page (⌘↵) and close (esc) on the right. Its height follows
/// the content up to the window's.
struct PeekSheet: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item
    /// The list under the sheet, in screen order, for ↑/↓ and "n of N".
    let ids: [String]
    @State var contentHeight: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Color(red: 5 / 255, green: 7 / 255, blue: 10 / 255).opacity(0.45)
                    .contentShape(Rectangle())
                    .onTapGesture { close() }
                    .accessibilityHidden(true)
                let limit = max(geo.size.height - 36 - 24 - 45, 120)
                let width = min(item.isMedia ? 1040 : 720, geo.size.width - 48)
                VStack(spacing: 0) {
                    // Above the content, so the bar's tooltips draw over it.
                    bar.zIndex(1)
                    Rectangle().fill(Theme.line).frame(height: 1)
                    if item.isMedia {
                        let wide = geo.size.width >= 900
                        MediaDetail(item: item, size: CGSize(width: width, height: MediaDetail.peekHeight(item, width: width, max: limit, wide: wide)), wide: wide)
                    } else {
                        ScrollView {
                            content
                                .padding(.horizontal, 28).padding(.top, 22).padding(.bottom, 28)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(height: min(max(contentHeight, 100), limit - (item.kind == .task ? 48 : 0)))
                        if item.kind == .task { TaskStrip(item: item) }
                    }
                }
                .frame(width: width)
                .background(Theme.raised)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.strongLine, lineWidth: 1))
                .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
                .shadow(color: .black.opacity(0.35), radius: 30, y: 24)
                .padding(.top, 36)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("peek")
        .background {
            // esc closes, as a key equivalent so it works wherever the keys are.
            Button("Close") { close() }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
    }

    @ViewBuilder var content: some View {
        if item.isNoteLike { NoteDetail(note: item) } else { DetailPanel(item: item) }
    }

    var position: Int? { ids.firstIndex(of: item.id) }

    var bar: some View {
        HStack(spacing: 4) {
            IconButton(icon: "chevron.up", help: "Previous (↑)", id: "peek.prev", tipAlignment: .topLeading) { step(-1) }
                .disabled((position ?? 0) <= 0)
            IconButton(icon: "chevron.down", help: "Next (↓)", id: "peek.next") { step(1) }
                .disabled(position.map { $0 >= ids.count - 1 } ?? true)
            if let position {
                Text("\(position + 1) of \(ids.count)").font(.mono(12)).foregroundStyle(Theme.ink3)
                    .padding(.leading, 6)
                    .accessibilityIdentifier("peek.position")
            }
            Text(ui.screenTitle).font(.system(size: 12.5)).foregroundStyle(Theme.ink3).lineLimit(1)
                .padding(.leading, 6)
                .accessibilityIdentifier("peek.where")
            Spacer(minLength: 8)
            ItemActions(item: item)
            Rectangle().fill(Theme.line).frame(width: 1, height: 16).padding(.horizontal, 6)
            IconButton(icon: "arrow.up.left.and.arrow.down.right", help: "Open as a page (⌘↵)", id: "peek.expand") { ui.expand() }
                .keyboardShortcut(.return, modifiers: .command)
            IconButton(icon: "xmark", help: "Close (esc)", id: "peek.close", tipAlignment: .topTrailing) { close() }
        }
        .padding(.horizontal, 8)
        .frame(height: 44)
    }

    func step(_ by: Int) {
        guard let position, ids.indices.contains(position + by) else { return }
        withAnimation(Motion.snappy) {
            ui.selection = ids[position + by]
            ui.highlight = ids[position + by]
        }
    }

    func close() { withAnimation(Motion.snappy) { ui.selection = nil } }
}

/// A 28pt square glyph button, as in the sheet bar.
struct IconButton: View {
    let icon: String
    let help: String
    let id: String
    /// Where the tooltip sits: centred under the button, or flush with its trailing edge near a window's edge.
    var tipAlignment: Alignment = .top
    let action: () -> Void
    @Environment(\.isEnabled) var enabled
    @State var hover = false
    @State var tip = false
    @State var tipTask: Task<Void, Never>?

    var body: some View {
        Button(action: action) {
            // Fit every glyph to one box, so wide symbols (safari, tray, trash) match thin ones (chevrons).
            Image(systemName: icon).resizable().scaledToFit().fontWeight(.semibold)
                .frame(width: glyph, height: glyph)
                .foregroundStyle(hover && enabled ? Theme.ink : Theme.ink2)
                .frame(width: 28, height: 28)
                .background(hover && enabled ? Theme.subtle : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
                .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(.plain).clickable()
        // Our own tooltip: the system's `.help` never shows over the peek.
        .onHover { inside in
            hover = inside
            tipTask?.cancel()
            if inside {
                tipTask = Task { try? await Task.sleep(for: .milliseconds(450)); if !Task.isCancelled { withAnimation(.easeOut(duration: 0.12)) { tip = true } } }
            } else {
                tip = false
            }
        }
        .simultaneousGesture(TapGesture().onEnded { tipTask?.cancel(); tip = false })
        .overlay(alignment: tipAlignment) {
            if tip {
                Text(help).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.ink)
                    .padding(.horizontal, 8).frame(height: 22)
                    .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.strongLine, lineWidth: 1))
                    .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                    .fixedSize()
                    .offset(y: 34)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel(help)
        .accessibilityIdentifier(id)
    }

    /// Thin glyphs look bigger at the same box, so they get a smaller one.
    var glyph: CGFloat { icon.hasPrefix("chevron") || icon == "xmark" ? 10 : icon == "doc.on.doc" ? 12 : 14 }
}

extension Item {
    /// Saved (not a task) and still in the Inbox.
    var canMoveOut: Bool { inboxAt != nil && kind != .task }
    var isMedia: Bool { kind == .image || kind == .video }
    /// What Copy text copies: the title over the note.
    var copyText: String { body.isEmpty ? title : "\(title)\n\n\(body)" }
}

// MARK: Full page

/// An item in place of the list: a note at a reading width, anything else as the peek shows it.
struct FullPage: View {
    @Environment(UIState.self) var ui
    let item: Item

    var body: some View {
        Group {
            if item.isMedia {
                GeometryReader { geo in MediaDetail(item: item, size: geo.size, wide: geo.size.width >= 900) }
            } else {
                ScrollView {
                    Group {
                        if item.isNoteLike {
                            NoteDetail(note: item, page: true).frame(maxWidth: 860, alignment: .leading)
                        } else {
                            DetailPanel(item: item).frame(maxWidth: 720, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 40).padding(.top, 34).padding(.bottom, 60)
                    .frame(maxWidth: .infinity)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { if item.kind == .task { TaskStrip(item: item) } }
            }
        }
        .id(item.id)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("page")
    }
}

// MARK: Capture bar

/// "Capture a thought, task or link" floating at the foot of list screens. ↵ captures to the Inbox: `#tag` words
/// become tags, a URL a link, and `!do` makes it a task in Do. ⌘N focuses it.
struct CaptureBar: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @State var text = ""
    @FocusState var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Button { submit() } label: {
                Image(systemName: "plus").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Theme.cobaltFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).clickable()
            .help("Capture to the Inbox")
            .accessibilityLabel("Capture")
            .accessibilityIdentifier("capture.add")
            TextField("Capture a thought, task or link", text: $text)
                .textFieldStyle(.plain).font(.system(size: 14)).foregroundStyle(Theme.ink)
                .focused($focused)
                .onSubmit { submit() }
                .onExitCommand { text = ""; focused = false }
                .accessibilityIdentifier("capture.input")
            hint("#tag")
            hint("!do")
            Keycap(text: "⌘N")
        }
        .padding(.horizontal, 8)
        .frame(height: 46)
        .frame(maxWidth: 620)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(focused ? Theme.cobalt.opacity(0.6) : Theme.strongLine, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
        .shadow(color: .black.opacity(0.3), radius: 20, y: 14)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .padding(.horizontal, 32).padding(.bottom, 18)
        .onChange(of: ui.captureFocus) { focused = true }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("capture-bar")
    }

    func hint(_ s: String) -> some View {
        Text(s).font(.mono(11.5, .medium)).foregroundStyle(Theme.ink3)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Theme.subtle.opacity(0.6), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .fixedSize()
            .accessibilityHidden(true)
    }

    func submit() {
        let (rest, task) = CaptureBar.parse(text)
        guard !rest.isEmpty else { return }
        withAnimation(Motion.snappy) {
            if task { model.captureTask(rest, quadrant: .do) } else { model.capture(rest) }
        }
        text = ""
        ui.toast(task ? "Added to Do" : "Captured to Inbox")
    }

    /// Splits a `!do` word off the text: whether it was there, and the rest.
    static func parse(_ text: String) -> (String, Bool) {
        let words = text.split(separator: " ", omittingEmptySubsequences: true)
        let task = words.contains { $0.lowercased() == "!do" }
        let rest = words.filter { $0.lowercased() != "!do" }.joined(separator: " ")
        return (rest.trimmingCharacters(in: .whitespacesAndNewlines), task)
    }
}

// MARK: Today card

/// The top of the Inbox: the day and its blocks as chips. "Plan the day" opens it into the week, the timeline
/// and the day note.
struct TodayCard: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        let open = ui.todayExpanded
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(isToday ? "Today" : model.selectedDate.formatted(.dateTime.weekday(.wide)))
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(model.selectedDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.mono(12)).foregroundStyle(Theme.ink3)
                Spacer()
                Button(open ? "Less" : "Plan the day") {
                    withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) { ui.todayExpanded.toggle() }
                }
                .buttonStyle(.plain).clickable()
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink2)
                .accessibilityIdentifier("today.toggle")
            }
            if open { expanded.padding(.top, 14) } else { chips.padding(.top, 10) }
        }
        .padding(.leading, 16).padding(.trailing, 14).padding(.vertical, 12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-card")
    }

    var isToday: Bool { Calendar.current.isDateInToday(model.selectedDate) }

    @ViewBuilder var chips: some View {
        let s = model.snapshot
        if s.blocks.isEmpty {
            Text("Nothing planned. Plan the day to block time for what matters.")
                .font(.system(size: 12.5)).foregroundStyle(Theme.ink3)
                .frame(height: 30, alignment: .leading)
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(s.blocks) { block in
                        BlockChip(block: block, item: block.itemId.flatMap { s.blockItems[$0] }, isToday: isToday) { item in
                            withAnimation(Motion.snappy) { ui.highlight = item.id; ui.selection = item.id }
                        }
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }

    var expanded: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 10) {
                WeekNav()
                WeekStrip()
                if !(!isToday && model.selectedDate < Clock.now) {
                    AddField(prompt: isToday ? "Add a task to today" : "Add a task to \(model.selectedDate.formatted(.dateTime.weekday(.wide)))",
                             id: "today.add") { t in
                        withAnimation(Motion.snappy) { model.addTaskToSelectedDay(t) }
                        ui.toast(isToday ? "Added to Do and today's plan" : "Added to Plan")
                    }
                    .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                Text("DAY NOTE").font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.ink3).padding(.top, 6)
                DayNoteBody(size: 13)
            }
            .frame(width: 300)
            Timeline(hourHeight: 32, compact: true, canAdd: true) { item in
                withAnimation(Motion.snappy) { ui.highlight = item.id; ui.selection = item.id }
            }
            .help("Click an empty half hour to add a block")
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 14)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

/// One block on the Today card: its start in SF Mono, tinted by quadrant, and its title. Past blocks fade; the
/// block under way is outlined.
struct BlockChip: View {
    let block: Block
    let item: Item?
    let isToday: Bool
    let open: (Item) -> Void
    @State var hover = false

    var body: some View {
        let q = item?.quadrant
        let now = Clock.minutes
        let past = isToday && block.endMin <= now
        let current = isToday && block.startMin <= now && block.endMin > now
        Button { if let item { open(item) } } label: {
            HStack(spacing: 7) {
                Text(hourText(block.startMin)).font(.mono(11.5, .medium)).foregroundStyle(q.map(Theme.q) ?? Theme.ink3)
                Text(item?.title ?? block.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
            }
            .padding(.leading, 8).padding(.trailing, 10).frame(height: 30)
            .background(current ? Theme.qTint(q ?? .do) : (hover ? Theme.subtle : Theme.subtle.opacity(0.6)),
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(current ? Theme.q(q ?? .do) : Theme.line, lineWidth: current ? 1.5 : 1))
            .opacity(past ? 0.45 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .onHover { hover = $0 }
        .disabled(item == nil)
        .accessibilityIdentifier("today.block.\(item?.title ?? block.title)")
    }
}
