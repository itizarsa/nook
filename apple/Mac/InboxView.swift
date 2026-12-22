import NookKit
import SwiftUI

struct InboxView: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui

    var body: some View {
        let inbox = model.snapshot.inbox
        let show = { (f: UIState.Filter) in ui.filter == nil || ui.filter == f }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ViewHeader(title: "Inbox", sub: "\(inbox.needsYou.count + inbox.todo.count + inbox.saved.count) items")
                Summary(inbox: inbox).padding(.bottom, 6)

                if show(.needs) {
                    SectionHeader(title: "Needs you", count: inbox.needsYou.count, id: "needs")
                    if inbox.needsYou.isEmpty {
                        Text("Nothing waiting. Agents that ask will show up here.")
                            .font(.system(size: 14)).foregroundStyle(Theme.ink3).padding(.top, 4)
                    }
                    VStack(spacing: 10) {
                        ForEach(inbox.needsYou) { QuestionCard(item: $0) }
                    }
                }
                if show(.todo) {
                    SectionHeader(title: "To do", count: inbox.todo.count, id: "todo")
                    ForEach(inbox.todo) { TaskRow(item: $0) }
                }
                if show(.saved) {
                    SectionHeader(title: "Saved", count: inbox.saved.count, id: "saved")
                    ForEach(inbox.saved) { SavedRow(item: $0) }
                }
                if ui.filter == nil {
                    SectionHeader(title: "Answered", count: inbox.answered.count, id: "answered")
                    ForEach(inbox.answered) { AnsweredRow(item: $0) }
                }
            }
            .frame(maxWidth: 880, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.top, 26)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("inbox")
    }
}

struct ViewHeader: View {
    let title: String
    var sub: String = ""
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(.system(size: 22, weight: .semibold)).tracking(-0.2).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(sub).font(.system(size: 13).monospacedDigit()).foregroundStyle(Theme.ink3)
        }
        .padding(.bottom, 12)
    }
}

/// The summary sentence; each count is a pill that filters the Inbox.
struct Summary: View {
    @Environment(UIState.self) var ui
    let inbox: Inbox

    var body: some View {
        let nq = inbox.needsYou.count, nt = inbox.doOpen, ns = inbox.saved.count
        FlowLayout(spacing: 5, lineSpacing: 4) {
            words(Date().longDay + ".")
            if nq > 0 {
                pill(.needs, "\(nq) \(nq == 1 ? "agent" : "agents")", fg: Theme.agentInk, bg: Theme.agentTint, dot: true)
                words("\(nq == 1 ? "needs" : "need") you,")
            } else {
                words("No agent is waiting on you,")
            }
            pill(.todo, "\(nt) \(nt == 1 ? "task" : "tasks")", fg: Theme.qInk(.do), bg: Theme.qTint(.do))
            words("to do today, and")
            pill(.saved, "\(ns) saves", fg: Theme.ink2, bg: Theme.panel3)
            words("to sort.")
        }
        .frame(maxWidth: 620, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("summary")
    }

    @ViewBuilder func words(_ s: String) -> some View {
        ForEach(Array(s.split(separator: " ").enumerated()), id: \.offset) { _, w in
            Text(String(w)).font(.system(size: 19)).foregroundStyle(Theme.ink)
        }
    }

    func pill(_ f: UIState.Filter, _ text: String, fg: Color, bg: Color, dot: Bool = false) -> some View {
        let pressed = ui.filter == f
        return Button {
            ui.filter = pressed ? nil : f
        } label: {
            HStack(spacing: 6) {
                if dot { Circle().fill(Theme.live).frame(width: 7, height: 7) }
                Text(text).font(.system(size: 15, weight: .semibold).monospacedDigit())
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 11).frame(height: 28)
            .background(bg, in: Capsule())
            .overlay(Capsule().strokeBorder(pressed ? fg : .clear, lineWidth: 2))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pill.\(f.rawValue)")
        .accessibilityLabel(text)
        .accessibilityAddTraits(pressed ? .isSelected : [])
    }
}

struct SectionHeader: View {
    let title: String
    let count: Int
    let id: String
    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.ink2)
                .accessibilityIdentifier("section.\(id)")
            Text("\(count)").font(.system(size: 12.5, weight: .medium).monospacedDigit()).foregroundStyle(Theme.ink3)
                .accessibilityIdentifier("count.\(id)")
            Rectangle().fill(Theme.line).frame(height: 1)
        }
        .padding(.top, 22).padding(.bottom, 8)
    }
}

struct QuestionCard: View {
    @Environment(NookModel.self) var model
    @Environment(UIState.self) var ui
    let item: Item
    @State var picked: Int?
    @State var reply = ""
    @State var leaving = false
    @FocusState var replyFocused: Bool

    var body: some View {
        let q = item.question ?? QuestionMeta(agent: "agent", choices: [])
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    Circle().fill(Theme.live).frame(width: 6, height: 6)
                    Text(q.agent).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.agentInk)
                }
                Text("asked").font(.system(size: 12.5)).foregroundStyle(Theme.ink3)
                Spacer()
                Text("waiting \(waitText(item.createdAt))").font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Theme.ink3)
            }
            Text(item.title).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let ctx = q.context {
                Text(ctx).font(.system(size: 13.5)).foregroundStyle(Theme.ink2).lineSpacing(3)
                    .frame(maxWidth: 600, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(Array(q.choices.enumerated()), id: \.offset) { i, choice in
                    ChoiceButton(text: choice, recommended: i == q.recommended, picked: picked == i) {
                        send(choice: i, label: choice)
                    }
                    .disabled(picked != nil)
                }
                TextField("Or reply in your words…", text: $reply)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .padding(.horizontal, 11)
                    .frame(width: 220, height: 32)
                    .background(replyFocused ? Theme.panel : Theme.panel2, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(replyFocused ? Theme.planBase : Theme.line))
                    .focused($replyFocused)
                    .onSubmit {
                        let text = reply.trimmingCharacters(in: .whitespaces)
                        if !text.isEmpty { send(text: text, label: text) }
                    }
                    .accessibilityIdentifier("reply.\(item.title)")
                    .accessibilityLabel("Reply to \(q.agent)")
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
        .opacity(leaving ? 0 : 1)
        .scaleEffect(leaving ? 0.98 : 1, anchor: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("question.\(item.title)")
    }

    func send(choice: Int? = nil, text: String? = nil, label: String) {
        picked = choice ?? -1
        Task {
            try? await Task.sleep(for: .milliseconds(380))
            withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.45)) { leaving = true }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.easeOut(duration: 0.3)) { model.answer(item, choice: choice, text: text) }
            ui.toast("Sent “\(label)” to \(item.question?.agent ?? "agent")")
        }
    }
}

struct ChoiceButton: View {
    let text: String
    let recommended: Bool
    let picked: Bool
    let action: () -> Void
    @State var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(text).font(.system(size: 13.5, weight: .medium))
                if recommended && !picked {
                    Text("recommended").font(.system(size: 11)).opacity(0.7)
                }
            }
            .foregroundStyle(recommended || picked ? Theme.panel : Theme.ink)
            .padding(.horizontal, 13).frame(height: 32)
            .background(background, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(recommended || picked ? .clear : Theme.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .accessibilityLabel(text)
        .accessibilityHint(recommended ? "Recommended" : "")
        .accessibilityIdentifier("choice.\(text)")
    }

    var background: Color {
        if picked { return Theme.ok }
        if recommended { return hover ? Color(hex: 0x2C2C31) : Theme.ink }
        return hover ? Theme.panel2 : Theme.panel
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct RowShell<Content: View>: View {
    @Environment(UIState.self) var ui
    let id: String?
    @ViewBuilder let content: Content
    @State var hover = false

    var body: some View {
        HStack(spacing: 12) { content }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(background, in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, -10)
            .contentShape(Rectangle())
            .onHover { hover = $0 }
            .onTapGesture {
                guard let id else { return }
                ui.selection = ui.selection == id ? nil : id
            }
    }

    var background: Color {
        if let id, ui.selection == id { return Theme.selectTint }
        return hover ? Theme.panel2 : .clear
    }
}

struct RowText: View {
    let title: String
    let sub: String
    var done = false
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 14, weight: .medium))
                .foregroundStyle(done ? Theme.ink3 : Theme.ink)
                .strikethrough(done, color: Theme.ink3)
                .lineLimit(1)
            if !sub.isEmpty {
                Text(sub).font(.system(size: 12.5)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TaskRow: View {
    @Environment(NookModel.self) var model
    let item: Item
    var body: some View {
        RowShell(id: item.id) {
            RingCheck(item: item) { model.toggleDone(item) }
            RowText(title: item.title, sub: item.subtitle, done: item.isDone)
            if let q = item.quadrant { TagChip(text: q.name, quadrant: q) }
            ForEach(item.tags, id: \.self) { TagChip(text: "#\($0)") }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task.\(item.title)")
    }
}

struct SavedRow: View {
    let item: Item
    var body: some View {
        RowShell(id: item.id) {
            KindWell(kind: item.kind)
            RowText(title: item.title, sub: item.subtitle.isEmpty ? item.kind.rawValue.capitalized : item.subtitle)
            ForEach(item.tags, id: \.self) { TagChip(text: "#\($0)") }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("saved.\(item.title)")
    }
}

struct AnsweredRow: View {
    let item: Item
    var body: some View {
        let q = item.question
        RowShell(id: nil) {
            KindWell(kind: .question)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                (Text("\(q?.agent ?? "") · you said ").foregroundStyle(Theme.ink3)
                    + Text(q?.answerText ?? "").foregroundStyle(Theme.ok).fontWeight(.medium))
                    .font(.system(size: 12.5)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(whenText(q?.answer?.at ?? item.updatedAt)).font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Theme.ink3)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("answered.\(item.title)")
    }
}
