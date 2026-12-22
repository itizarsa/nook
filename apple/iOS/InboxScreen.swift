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
                CaptureBar()
                .padding(.horizontal, 12).padding(.bottom, 6)
            }
        }
    }
}

struct Summary: View {
    let inbox: Inbox
    var body: some View {
        let nt = inbox.doOpen, ns = inbox.saved.count
        FlowLayout(spacing: 5, lineSpacing: 4) {
            Text(Date().formatted(.dateTime.weekday(.wide)) + ".")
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

    func pill(_ id: String, _ text: String, _ fg: Color, _ bg: Color) -> some View {
        Text(text).font(.system(size: 15, weight: .semibold).monospacedDigit())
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
