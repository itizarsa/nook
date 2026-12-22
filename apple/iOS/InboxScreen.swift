import NookKit
import SwiftUI

enum InboxScope: String { case all, todo, saved }

struct InboxScreen: View {
    @Environment(NookModel.self) var model
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var settingsOpen = false
    @State var scope = InboxScope.all

    var body: some View {
        let inbox = model.snapshot.inbox
        let todoOpen = inbox.todo.filter { !$0.isDone }.count
        NavigationStack {
            List {
                Section {
                    PhoneHeader(eyebrow: Clock.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)), title: "Inbox") {
                        Button { settingsOpen = true } label: {
                            Image(systemName: "gearshape").font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.ink2)
                                .frame(width: 36, height: 36)
                                .background(Theme.surface, in: Circle())
                                .overlay(Circle().strokeBorder(Theme.line, lineWidth: 0.75))
                                .frame(width: 44, height: 44).contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Settings")
                        .accessibilityIdentifier("settings")
                    }
                    .bareRow(top: 4)
                    Segmented(options: [(.all, "All · \(todoOpen + inbox.saved.count)"), (.todo, "To do · \(todoOpen)"), (.saved, "Saved · \(inbox.saved.count)")],
                              selection: $scope) { "scope.\($0.rawValue)" }
                        .bareRow(top: 6, bottom: 2)
                }
                if scope != .saved {
                    Section {
                        ForEach(inbox.todo) { item in PhoneTaskRow(item: item) }
                    } header: {
                        GroupLabel(title: "To do", count: inbox.todo.count, id: "todo")
                    }
                }
                if scope != .todo {
                    Section {
                        ForEach(inbox.saved) { item in
                            HStack(spacing: 12) {
                                KindThumb(item: item)
                                PhoneRowText(title: item.title, sub: item.subtitle.isEmpty ? libraryMeta(item) : item.subtitle, agent: item.capturedByAgent)
                            }
                            .listRowBackground(Theme.surface)
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("saved.\(item.title)")
                        }
                    } header: {
                        GroupLabel(title: "Saved", count: inbox.saved.count, id: "saved")
                    }
                }
            }
            .alcoveList()
            .animation(Motion.pick(Motion.move, reduce: reduceMotion), value: inbox)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $settingsOpen) { SettingsScreen().environment(model) }
            .safeAreaInset(edge: .bottom) {
                CaptureBar().padding(.horizontal, 16).padding(.bottom, 8)
            }
        }
        .accessibilityIdentifier("inbox")
    }
}

struct PhoneTaskRow: View {
    @Environment(NookModel.self) var model
    let item: Item

    var body: some View {
        HStack(spacing: 12) {
            TaskCheck(item: item, size: 20) { model.toggleDone(item) }
            PhoneRowText(title: item.title, sub: model.taskMeta(item), done: item.isDone)
            if let b = model.block(for: item), let q = item.quadrant {
                Text(hourText(b.startMin)).font(.mono(12, .medium)).foregroundStyle(Theme.q(q))
            }
        }
        .listRowBackground(Theme.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task.\(item.title)")
    }
}

struct PhoneRowText: View {
    let title: String
    let sub: String
    var done = false
    var agent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 15.5, weight: .medium)).foregroundStyle(done ? Theme.ink3 : Theme.ink)
                .strikethrough(done, color: Theme.ink3).lineLimit(2)
            if !sub.isEmpty {
                HStack(spacing: 6) {
                    if agent { Circle().fill(Theme.live).frame(width: 5.5, height: 5.5) }
                    Text(sub).font(.system(size: 13)).foregroundStyle(Theme.ink3).lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 3)
    }
}

/// A capsule above the tab bar; focused, it grows into a card with destination pills.
struct CaptureBar: View {
    @Environment(NookModel.self) var model
    @Environment(Toaster.self) var toaster
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var text = ""
    @State var destination: Destination = .inbox
    @State var count = 0
    @FocusState var focused: Bool

    enum Destination: String, CaseIterable { case inbox, `do`, plan, today }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if !focused {
                    Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.cobalt)
                        .transition(.opacity)
                }
                TextField("Capture anything…", text: $text)
                    .font(.system(size: 16.5))
                    .foregroundStyle(Theme.ink)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(submit)
                    .accessibilityIdentifier("capture")
                if !focused { mic(filled: true) }
            }
            if focused {
                HStack(spacing: 7) {
                    ForEach(Destination.allCases, id: \.self) { pill($0) }
                    Spacer(minLength: 0)
                    mic(filled: false)
                    Button(action: submit) {
                        Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 32, height: 32).background(Theme.cobalt, in: Circle())
                    }
                    .accessibilityLabel("Add")
                    .accessibilityIdentifier("capture.send")
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(.leading, 16).padding(.trailing, focused ? 16 : 7).padding(.vertical, focused ? 16 : 7)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: focused ? 20 : 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: focused ? 20 : 23, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.8))
        .shadow(color: .black.opacity(focused ? 0.14 : 0.08), radius: focused ? 18 : 10, y: 4)
        .animation(Motion.pick(Motion.snappy, reduce: reduceMotion), value: focused)
        .sensoryFeedback(.success, trigger: count)
    }

    func mic(filled: Bool) -> some View {
        Button {} label: {
            Image(systemName: "mic.fill").font(.system(size: 14))
                .foregroundStyle(filled ? .white : Theme.ink2)
                .frame(width: 32, height: 32)
                .background(filled ? Theme.cobalt : Theme.subtle, in: Circle())
                .frame(width: 44, height: 44).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .padding(-6)
        .accessibilityLabel("Dictate")
    }

    func pill(_ d: Destination) -> some View {
        let on = destination == d
        let color: Color = d == .do ? Theme.q(.do) : d == .plan ? Theme.cobalt : Theme.ink2
        return Button { withAnimation(Motion.snappy) { destination = on ? .inbox : d } } label: {
            Text(d == .inbox ? "Inbox" : d == .today ? "Today" : d.rawValue.capitalized)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(on ? .white : color)
                .padding(.horizontal, 11).frame(height: 30)
                .background(on ? color : Theme.subtle, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("capture.\(d.rawValue)")
    }

    func submit() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { focused = false; return }
        switch destination {
        case .inbox: model.capture(t)
        case .do: model.captureTask(t, quadrant: .do)
        case .plan: model.captureTask(t, quadrant: .plan)
        case .today: model.captureTask(t, quadrant: .do, today: true)
        }
        text = ""
        count += 1
        toaster.show(destination == .inbox ? "Captured to Inbox" : destination == .today ? "Added to Today" : "Added to \(destination.rawValue.capitalized)")
        destination = .inbox
    }
}
