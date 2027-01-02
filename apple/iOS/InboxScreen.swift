import NookKit
import SwiftUI

enum InboxScope: String { case all, todo, saved }

struct InboxScreen: View {
    @Environment(NookModel.self) var model
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(Router.self) var router
    @Environment(Toaster.self) var toaster
    @State var settingsOpen = false
    /// Select mode: the list shows checkmarks and a bar to move out or delete what is picked.
    @State var editMode = EditMode.inactive
    @State var picked = Set<String>()
    @State var searchOpen = false
    @State var scope = InboxScope.all

    var body: some View {
        let inbox = model.snapshot.inbox
        let todoOpen = inbox.todo.count
        let selecting = editMode.isEditing
        NavigationStack(path: router.path(.inbox)) {
            List(selection: $picked) {
                Section {
                    PhoneHeader(eyebrow: Clock.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)), title: "Inbox") {
                        HStack(spacing: 0) {
                            if selecting {
                                Button("Done") { setSelecting(false) }
                                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.cobalt)
                                    .frame(minHeight: 44)
                                    .accessibilityIdentifier("select.done")
                            } else {
                                SyncPill().padding(.trailing, 6)
                                headerButton("checkmark.circle", label: "Select", id: "select") { setSelecting(true) }
                                headerButton("magnifyingglass", label: "Search", id: "search.open") { searchOpen = true }
                                headerButton("gearshape", label: "Settings", id: "settings") { settingsOpen = true }
                            }
                        }
                    }
                    .bareRow(top: 4)
                    Segmented(options: [(.all, "All · \(todoOpen + inbox.saved.count)"), (.todo, "To do · \(todoOpen)"), (.saved, "Saved · \(inbox.saved.count)")],
                              selection: $scope) { "scope.\($0.rawValue)" }
                        .bareRow(top: 6, bottom: 2)
                }
                // The day plan, as on the Mac's Inbox side panel.
                if scope != .saved && !selecting { TodaySection() }
                if scope != .saved {
                    Section {
                        ForEach(inbox.todo) { item in
                            if selecting {
                                PhoneRowText(title: item.title, sub: model.taskMeta(item)).listRowBackground(Theme.surface)
                                    .tag(item.id).accessibilityIdentifier("task.\(item.title)")
                            } else {
                                PhoneTaskRow(item: item)
                            }
                        }
                        if inbox.todo.isEmpty {
                            Text("No tasks. Capture one below.").font(.subheadline).foregroundStyle(Theme.ink3).listRowBackground(Theme.surface)
                        }
                    } header: {
                        GroupLabel(title: "To do", count: inbox.todo.count, id: "todo")
                    }
                    if !selecting { CompletedSection(tasks: inbox.completed, inboxOnly: true) }
                }
                if scope != .todo {
                    Section {
                        ForEach(inbox.saved) { item in
                            let row = PhoneSavedRow(item: item)
                            if selecting {
                                row.listRowBackground(Theme.surface).tag(item.id).accessibilityElement(children: .combine).accessibilityIdentifier("saved.\(item.title)")
                            } else {
                                // Notes push their note screen; links, media and text their detail.
                                NavigationLink(value: ItemRoute(id: item.id)) { row }
                                .rowMenu(item)
                                .accessibilityIdentifier("saved.\(item.title)")
                                .listRowBackground(Theme.surface)
                            }
                        }
                        if inbox.saved.isEmpty {
                            Text("Nothing saved. Share links, images or text into Nook.").font(.subheadline).foregroundStyle(Theme.ink3)
                                .listRowBackground(Theme.surface)
                        }
                    } header: {
                        HStack {
                            GroupLabel(title: "Saved", count: inbox.saved.count, id: "saved")
                            Spacer()
                            if !inbox.saved.isEmpty && !selecting {
                                // No confirmation: the toast's Undo puts them all back.
                                Button("Move all out") { moveOut(inbox.saved.map(\.id)) }
                                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.cobalt).textCase(nil)
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("saved.moveAll")
                            }
                        }
                    }
                }
            }
            .alcoveList()
            .environment(\.editMode, $editMode)
            .animation(Motion.pick(Motion.move, reduce: reduceMotion), value: inbox)
            .animation(Motion.pick(Motion.snappy, reduce: reduceMotion), value: selecting)
            .toolbar(selecting ? .hidden : .visible, for: .tabBar)
            .toolbar(.hidden, for: .navigationBar)
            .itemDetailDestination()
            .sheet(isPresented: $settingsOpen) { SettingsScreen().environment(model) }
            .sheet(isPresented: $searchOpen) { SearchSheet().environment(model).environment(router) }
            .safeAreaInset(edge: .bottom) {
                if selecting {
                    selectionBar.padding(.horizontal, 16).padding(.bottom, 8)
                } else {
                    CaptureBar().padding(.horizontal, 16).padding(.bottom, 8)
                }
            }
        }
        .accessibilityIdentifier("inbox")
    }

    /// Select mode's bar, in place of the capture bar: the count, Move out and Delete.
    var selectionBar: some View {
        let ids = Array(picked)
        return HStack(spacing: 12) {
            Text(picked.isEmpty ? "Select items" : "\(picked.count) selected")
                .font(.system(size: 15, weight: .medium)).foregroundStyle(picked.isEmpty ? Theme.ink3 : Theme.ink)
                .contentTransition(.numericText())
                .accessibilityIdentifier("select.count")
            Spacer()
            Button { moveOut(ids) } label: { Label("Move out", systemImage: "tray.and.arrow.up") }
                .accessibilityIdentifier("select.moveOut")
            Button(role: .destructive) { delete(ids) } label: { Label("Delete", systemImage: "trash") }
                .tint(Theme.q(.do))
                .accessibilityIdentifier("select.delete")
        }
        .font(.system(size: 15, weight: .semibold))
        .disabled(picked.isEmpty)
        .padding(.horizontal, 18).frame(height: 52)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.8))
        .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
    }

    func setSelecting(_ on: Bool) {
        withAnimation(Motion.pick(Motion.snappy, reduce: reduceMotion)) {
            picked = []
            editMode = on ? .active : .inactive
        }
    }

    /// Files items out of the Inbox; one Undo puts them all back.
    func moveOut(_ ids: [String]) {
        let n = withAnimation(Motion.pick(Motion.move, reduce: reduceMotion)) { model.file(ids) }
        if editMode.isEditing { setSelecting(false) }
        if n > 0 { toaster.showFiled("Moved \(counted(n, "item")) out of Inbox", model: model) }
    }

    /// Deletes items; one Undo restores them all.
    func delete(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        withAnimation(Motion.pick(Motion.move, reduce: reduceMotion)) { model.delete(ids) }
        setSelecting(false)
        toaster.showDeleted("Deleted \(counted(ids.count, "item"))", model: model)
    }

    func headerButton(_ symbol: String, label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.ink2)
                .frame(width: 36, height: 36)
                .background(Theme.surface, in: Circle())
                .overlay(Circle().strokeBorder(Theme.line, lineWidth: 0.75))
                .frame(width: 44, height: 44).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

struct PhoneTaskRow: View {
    @Environment(NookModel.self) var model
    let item: Item

    var body: some View {
        HStack(spacing: 12) {
            TaskCheck(item: item, size: 20) { model.toggleDone(item) }
            OpenTask(item: item) {
                HStack(spacing: 12) {
                    PhoneRowText(title: item.title, sub: model.taskMeta(item), done: item.isDone)
                    if let b = model.block(for: item), let q = item.quadrant {
                        Text(hourText(b.startMin)).font(.mono(12, .medium)).foregroundStyle(Theme.q(q))
                    }
                }
            }
        }
        .listRowBackground(Theme.surface)
        .contentShape(Rectangle())
        .rowMenu(item)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task.\(item.title)")
    }
}

/// The part of a task row beside its check: a tap pushes the task's detail. A long press opens the row menu
/// instead, so the release that ends it doesn't also push.
struct OpenTask<Label: View>: View {
    @Environment(Router.self) var router
    @Environment(RowMenu.self) var menu
    let item: Item
    @ViewBuilder var label: Label

    var body: some View {
        Button { if menu.item == nil { router.open(item.id) } } label: { label.contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the task")
            .accessibilityIdentifier("open.\(item.title)")
    }
}

struct PhoneRowText: View {
    let title: String
    let sub: String
    var done = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 15.5, weight: .medium)).foregroundStyle(done ? Theme.ink3 : Theme.ink)
                .strikethrough(done, color: Theme.ink3).lineLimit(2)
            if !sub.isEmpty {
                Text(sub).font(.system(size: 13)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 3)
    }
}

/// A saved item on the Inbox, Library and tag lists, as the Mac's `SavedRow`: picture, title over its source and note,
/// then when it was saved. Tags stay in the detail; the row has no room for them.
struct PhoneSavedRow: View {
    let item: Item

    var body: some View {
        HStack(spacing: 12) {
            KindThumb(item: item, width: 44, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayTitle).font(.system(size: 15.5, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(2)
                SourceLine(item: item, size: 13)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(savedDate(item)).font(.mono(12)).foregroundStyle(Theme.ink3).lineLimit(1)
        }
        .padding(.vertical, 3)
        // Under the title; left alone, the rule starts at the first text, which can be the picture's initials.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] + 56 }
    }
}

/// A capsule above the tab bar; focused, it grows into a card with destination pills.
struct CaptureBar: View {
    @Environment(NookModel.self) var model
    @Environment(Toaster.self) var toaster
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var text = ""
    @State var destination: CaptureDestination = .inbox
    @State var count = 0
    @State var dictation = Dictation()
    /// The text before dictation started; the transcript goes after it.
    @State var spoken = ""
    @FocusState var focused: Bool
    /// The keyboard is up for some field; when it isn't this one, the bar steps aside so it doesn't cover it.
    @State var keyboardUp = false

    var body: some View {
        let aside = keyboardUp && !focused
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
                // Beside the field, so the pills keep their row.
                if focused {
                    Button { Task { await dictate() } } label: {
                        Image(systemName: dictation.listening ? "stop.fill" : "mic.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(dictation.listening ? .white : Theme.ink2)
                            .frame(width: 32, height: 32)
                            .background(dictation.listening ? Theme.doFill : Theme.subtle, in: Circle())
                            .symbolEffect(.pulse, isActive: dictation.listening)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(dictation.listening ? "Stop dictation" : "Dictate")
                    .accessibilityIdentifier("capture.mic")
                    .transition(.opacity)
                }
            }
            if focused {
                HStack(spacing: 7) {
                    DestinationPills(selection: $destination)
                    Spacer(minLength: 0)
                    Button(action: submit) {
                        Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 32, height: 32).background(Theme.cobaltFill, in: Circle())
                    }
                    .accessibilityLabel("Add")
                    .accessibilityIdentifier("capture.send")
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, focused ? 16 : 13)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: focused ? 20 : 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: focused ? 20 : 23, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.8))
        .shadow(color: .black.opacity(focused ? 0.14 : 0.08), radius: focused ? 18 : 10, y: 4)
        .animation(Motion.pick(Motion.snappy, reduce: reduceMotion), value: focused)
        .sensoryFeedback(.success, trigger: count)
        .opacity(aside ? 0 : 1)
        .frame(height: aside ? 0 : nil)
        .allowsHitTesting(!aside)
        .accessibilityHidden(aside)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
        .onChange(of: dictation.error) { _, e in if let e { toaster.show(e) } }
        .onChange(of: focused) { _, f in if !f, dictation.listening { dictation.stop() } }
    }

    func dictate() async {
        spoken = text.trimmingCharacters(in: .whitespaces)
        await dictation.toggle { heard in
            text = spoken.isEmpty ? heard : "\(spoken) \(heard)"
        }
    }

    func submit() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if dictation.listening { dictation.stop() }
        guard !t.isEmpty else { focused = false; return }
        model.capture(t, to: destination)
        text = ""
        count += 1
        toaster.show(destination.toast)
        destination = .inbox
    }
}
