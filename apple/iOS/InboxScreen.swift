import NookKit
import SwiftUI

struct InboxScreen: View {
    @Environment(NookModel.self) var model
    @Binding var toast: String?
    @State var settingsOpen = false

    var body: some View {
        let inbox = model.snapshot.inbox
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Summary(inbox: inbox).padding(.horizontal, 20).padding(.bottom, 8)
                    GroupedSection(title: "To do", count: inbox.todo.count, id: "todo") {
                        ForEach(inbox.todo) { item in
                            PhoneRow {
                                RingCheck(item: item, size: 22) { model.toggleDone(item) }
                                PhoneRowText(title: item.title, sub: item.subtitle, done: item.isDone)
                            }
                            .accessibilityIdentifier("task.\(item.title)")
                        }
                    }
                    GroupedSection(title: "Saved", count: inbox.saved.count, id: "saved") {
                        ForEach(inbox.saved) { item in
                            PhoneRow {
                                KindWell(kind: item.kind)
                                PhoneRowText(title: item.title, sub: item.subtitle.components(separatedBy: " · ").first ?? "")
                            }
                        }
                    }
                    GroupedSection(title: "Answered", count: inbox.answered.count, id: "answered") {
                        ForEach(inbox.answered) { item in
                            PhoneRow {
                                KindWell(kind: .question)
                                PhoneRowText(title: item.title, sub: "\(item.question?.agent ?? "") · you said \(item.question?.answerText ?? "")")
                            }
                            .accessibilityIdentifier("answered.\(item.title)")
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .background(Theme.iosGround)
            .navigationTitle("Inbox")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { settingsOpen = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                        .accessibilityIdentifier("settings")
                }
            }
            .sheet(isPresented: $settingsOpen) { SettingsScreen().environment(model) }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    if let q = inbox.needsYou.first {
                        DarkQuestionCard(item: q, total: inbox.needsYou.count) { label in
                            withAnimation { toast = "Sent “\(label)” to \(q.question?.agent ?? "agent")" }
                        }
                        .id(q.id)
                    }
                    CaptureBar()
                }
                .padding(.horizontal, 12).padding(.bottom, 6)
            }
        }
    }
}

struct Summary: View {
    let inbox: Inbox
    var body: some View {
        let nq = inbox.needsYou.count, nt = inbox.doOpen, ns = inbox.saved.count
        FlowLayout(spacing: 5, lineSpacing: 4) {
            Text(Date().formatted(.dateTime.weekday(.wide)) + ".")
            if nq > 0 {
                pill("needs", "\(nq) \(nq == 1 ? "agent" : "agents")", Theme.agentInk, Theme.agentTint, dot: true)
                Text(nq == 1 ? "needs you," : "need you,")
            } else {
                Text("No agent is waiting,")
            }
            pill("todo", "\(nt) to do", Theme.qInk(.do), Theme.qTint(.do))
            Text("today, and")
            pill("saved", "\(ns) saves", Theme.ink2, Theme.panel3)
            Text("to sort.")
        }
        .font(.system(size: 17))
        .foregroundStyle(Theme.ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("summary")
    }

    func pill(_ id: String, _ text: String, _ fg: Color, _ bg: Color, dot: Bool = false) -> some View {
        HStack(spacing: 5) {
            if dot { Circle().fill(Theme.live).frame(width: 6, height: 6) }
            Text(text).font(.system(size: 15, weight: .semibold).monospacedDigit())
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 10).frame(height: 26)
        .background(bg, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("pill.\(id)")
    }
}

struct GroupedSection<Content: View>: View {
    let title: String
    let count: Int
    let id: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(title.uppercased()).accessibilityIdentifier("section.\(id)")
                Text("\(count)").monospacedDigit().accessibilityIdentifier("count.\(id)")
            }
            .font(.system(size: 13)).foregroundStyle(Theme.iosSecondary)
            .padding(.horizontal, 20).padding(.top, 18)
            VStack(spacing: 0) { content }
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
        }
    }
}

struct PhoneRow<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        HStack(spacing: 12) { content }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(minHeight: 52)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.5).padding(.leading, 48) }
            .accessibilityElement(children: .contain)
    }
}

struct PhoneRowText: View {
    let title: String
    let sub: String
    var done = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 16)).foregroundStyle(done ? Theme.ink3 : Theme.ink)
                .strikethrough(done, color: Theme.ink3).lineLimit(1)
            if !sub.isEmpty { Text(sub).font(.system(size: 13)).foregroundStyle(Theme.iosSecondary).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The waiting agent question, a dark card above the capture bar.
struct DarkQuestionCard: View {
    @Environment(NookModel.self) var model
    let item: Item
    let total: Int
    let sent: (String) -> Void
    @State var picked: Int?
    @State var reply = ""

    var body: some View {
        let q = item.question ?? QuestionMeta(agent: "agent", choices: [])
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 5) {
                    Circle().fill(Theme.live).frame(width: 6, height: 6)
                    Text(q.agent).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.agentOnDark)
                }
                Spacer()
                Text("1 of \(total) · waiting \(waitText(item.createdAt))").font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.55))
            }
            Text(item.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach(Array(q.choices.enumerated()), id: \.offset) { i, choice in
                    let rec = i == q.recommended
                    Button { send(choice: i, label: choice) } label: {
                        VStack(spacing: 0) {
                            Text(choice).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                            if rec && picked == nil { Text("recommended").font(.system(size: 10)).opacity(0.6) }
                        }
                        .foregroundStyle(picked == i ? .white : (rec ? Theme.ink : .white))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(picked == i ? Theme.ok : (rec ? Theme.panel : Theme.iosControlDark), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .disabled(picked != nil)
                    .accessibilityLabel(choice)
                    .accessibilityIdentifier("choice.\(choice)")
                }
            }
            TextField("", text: $reply, prompt: Text("Reply in your words…").foregroundStyle(.white.opacity(0.45)))
                .font(.system(size: 15)).foregroundStyle(.white)
                .padding(.horizontal, 12).frame(height: 40)
                .background(Theme.iosControlDark, in: RoundedRectangle(cornerRadius: 12))
                .submitLabel(.send)
                .onSubmit {
                    let t = reply.trimmingCharacters(in: .whitespaces)
                    if !t.isEmpty { send(text: t, label: t) }
                }
                .accessibilityIdentifier("reply")
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .background(Theme.iosCardDark, in: RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.5), radius: 15, y: 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("question-card")
    }

    func send(choice: Int? = nil, text: String? = nil, label: String) {
        picked = choice ?? -1
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeOut(duration: 0.35)) { model.answer(item, choice: choice, text: text) }
            sent(label)
        }
    }
}

struct CaptureBar: View {
    @Environment(NookModel.self) var model
    @State var text = ""

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.iosSecondary)
            TextField("Capture anything", text: $text)
                .font(.system(size: 17))
                .submitLabel(.done)
                .onSubmit {
                    model.capture(text)
                    text = ""
                }
                .accessibilityIdentifier("capture")
            Button {} label: {
                Image(systemName: "mic.fill").font(.system(size: 15)).foregroundStyle(.white)
                    .frame(width: 34, height: 34).background(Theme.ink, in: Circle())
            }
            .accessibilityLabel("Dictate")
        }
        .padding(.leading, 16).padding(.trailing, 7)
        .frame(height: 48)
        .background(Theme.panel, in: Capsule())
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    }
}
