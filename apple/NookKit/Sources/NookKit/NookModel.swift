import AuthenticationServices
import Foundation
import GRDB
import Observation

/// Everything the UI shows, read in one observation of the local database.
public struct Snapshot: Equatable, Sendable {
    public var inbox = Inbox()
    public var matrix: [Quadrant: [Item]] = [:]
    public var blocks: [Block] = []
    public var blockItems: [String: Item] = [:]
    public var busyDates: Set<String> = []
    /// Each task's next block from today on, by item id.
    public var scheduled: [String: Block] = [:]
    public var dayNote: Item?
    public var notes: [Item] = []
    public var library: [Item] = []
    /// Tags on live items, by name, with counts.
    public var tags: [TagCount] = []
    /// Done tasks across all quadrants, newest done first.
    public var completed: [Item] = []
    /// The Scratchpad note, once it has been written.
    public var scratchpad: Item?
    /// Local writes still waiting to push.
    public var pending = 0
    public init() {}

    public func openCount(_ q: Quadrant) -> Int { matrix[q]?.filter { !$0.isDone }.count ?? 0 }
    public func libraryCount(_ k: Kind) -> Int { library.filter { $0.kind == k }.count }
}

/// App state shared by the Mac and iOS apps. Reads come from GRDB; writes go through `Store` and trigger a sync.
@MainActor @Observable
public final class NookModel {
    public let db: AppDatabase
    public let store: Store
    public private(set) var snapshot = Snapshot()
    public private(set) var syncStatus: SyncStatus = .off
    public var selectedDate: Date { didSet { observe() } }
    public var calendar: Calendar = {
        var c = Calendar.current
        c.firstWeekday = 2 // weeks start on Monday, as in the prototype strip
        return c
    }()

    @ObservationIgnored var cancellable: AnyDatabaseCancellable?
    /// Signed in with Google (an OAuth login is stored).
    public private(set) var signedIn = false
    /// The account email from the token claims, when present.
    public private(set) var account: String?
    public private(set) var signingIn = false
    public private(set) var authError: String?
    /// Sync has credentials: the Google login, or the Advanced service token.
    public private(set) var connected = false

    @ObservationIgnored let settings: SyncSettings
    @ObservationIgnored let networking: Bool
    @ObservationIgnored let captures: PendingCaptures?
    @ObservationIgnored let media: LocalMedia?
    @ObservationIgnored let tagFile: TagFile?
    @ObservationIgnored var oauth: OAuthClient
    @ObservationIgnored var engine: SyncEngine?
    @ObservationIgnored var client: APIClient?
    @ObservationIgnored var loop: Task<Void, Never>?
    /// The day `today` meant at the last check, so a day change can tell if the user was on today.
    @ObservationIgnored var today: Date
    @ObservationIgnored var dayObserver: (any NSObjectProtocol)?

    /// `networking: false` keeps sync and sign-in off the network (UI tests).
    /// `captures` are shares from the Share Extension; `media` keeps their files until sync uploads them; `tagFile`
    /// gives the extension the owner's tags.
    public init(db: AppDatabase, settings: SyncSettings, networking: Bool = true, now: Date = Date(),
                captures: PendingCaptures? = nil, media: LocalMedia? = nil, tagFile: TagFile? = nil) {
        self.db = db
        self.store = Store(db)
        self.settings = settings
        self.networking = networking
        self.captures = captures
        self.media = media
        self.tagFile = tagFile
        self.oauth = OAuthClient(server: settings.serverURL, store: settings.secrets)
        self.selectedDate = now
        self.today = now
        observe()
        writeTagFile()
        dayObserver = NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.dayChanged() }
        }
        ingestCaptures()
        configureSync()
    }

    /// The model the apps launch with. `-uitest` gives a fresh seeded in-memory database, no network and
    /// no Keychain; `-uitestSignedIn` adds a fake Google login, `-uitestEmpty` skips the seed,
    /// `-uitestGallery` seeds `SampleGallery` instead.
    public static func launch(seedIfEmpty: Bool) -> NookModel {
        let args = ProcessInfo.processInfo.arguments
        do {
            if args.contains("-uitest") {
                let db = try AppDatabase.inMemory()
                let secrets = MemoryStore()
                if args.contains("-uitestSignedIn") {
                    let fake = OAuthTokens(accessToken: "uitest", refreshToken: "uitest", expiresAt: .distantFuture, email: "owner@example.com")
                    secrets.save(OAuthClient.tokensAccount, String(decoding: try JSONEncoder().encode(fake), as: UTF8.self))
                }
                let defaults = UserDefaults(suiteName: "nook.uitest") ?? .standard
                defaults.removePersistentDomain(forName: "nook.uitest")
                // `-uitestCaptures` leaves shares as the Share Extension would, for the launch to take in.
                let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("uitest", isDirectory: true)
                try? FileManager.default.removeItem(at: tmp)
                let captures = PendingCaptures(dir: tmp.appendingPathComponent("Captures"))
                let media = LocalMedia(dir: tmp.appendingPathComponent("Media"))
                if args.contains("-uitestGallery") {
                    try SampleGallery.load(into: db, media: media)
                } else if !args.contains("-uitestEmpty") {
                    try SampleData.load(into: db)
                }
                if args.contains("-uitestCaptures") { try SampleData.captures(into: captures) }
                return NookModel(db: db, settings: SyncSettings(secrets: secrets, defaults: defaults), networking: false,
                                 captures: captures, media: media, tagFile: args.contains("-uitestGallery") ? .shared() : nil)
            }
            let db = try AppDatabase.onDisk()
            if seedIfEmpty, try SampleData.isEmpty(db) { try SampleData.load(into: db) }
            #if os(macOS)
            // No Share Extension on the Mac: drops and pastes leave their captures here.
            let captures: PendingCaptures? = try PendingCaptures.onDisk()
            #else
            let captures = PendingCaptures.shared()
            #endif
            return NookModel(db: db, settings: SyncSettings(secrets: systemSecretStore()), captures: captures, media: captures == nil ? nil : try LocalMedia.onDisk(), tagFile: .shared())
        } catch {
            fatalError("Could not open the Nook database: \(error)")
        }
    }

    /// Moves the selected day by whole weeks (the week strip's chevrons).
    public func shiftWeek(_ weeks: Int) {
        if let d = calendar.date(byAdding: .day, value: 7 * weeks, to: selectedDate) { selectedDate = d }
    }

    /// Past midnight: if the user was on today, move to the new today; else re-query, as `today` feeds the queries.
    public func dayChanged(_ now: Date = Date()) {
        let wasToday = calendar.isDate(selectedDate, inSameDayAs: today)
        today = now
        if wasToday { selectedDate = now } else { observe() }
    }

    /// Back to today (the week strip's Today button).
    public func goToToday(_ now: Date = Date()) { selectedDate = now }

    /// The selected day is in this week.
    public func showsCurrentWeek(_ now: Date = Date()) -> Bool {
        calendar.isDate(selectedDate, equalTo: now, toGranularity: .weekOfYear)
    }

    public var weekDates: [Date] {
        let start = calendar.dateInterval(of: .weekOfYear, for: selectedDate)?.start ?? selectedDate
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    func observe() {
        let date = dayString(selectedDate, calendar: calendar)
        let week = weekDates.map { dayString($0, calendar: calendar) }
        let today = dayString(Date(), calendar: calendar)
        let observation = ValueObservation.tracking { db -> Snapshot in
            var s = Snapshot()
            s.inbox = try Queries.inbox(db)
            s.matrix = try Queries.matrix(db)
            s.blocks = try Queries.blocks(db, date: date)
            s.blockItems = Dictionary(uniqueKeysWithValues: try Queries.items(db, ids: s.blocks.compactMap(\.itemId)).map { ($0.id, $0) })
            s.busyDates = try Queries.busyDates(db, dates: week)
            s.scheduled = try Queries.nextBlocks(db, from: today)
            s.dayNote = try Queries.dayNote(db, date: date)
            s.notes = try Queries.notes(db)
            s.library = try Queries.library(db)
            s.tags = try Queries.tags(db)
            s.completed = try Queries.completed(db)
            s.scratchpad = try Queries.scratchpad(db)
            s.pending = try Pending.fetchCount(db)
            return s
        }
        cancellable = observation.start(in: db.writer, scheduling: .immediate, onError: { error in
            print("Nook observation failed: \(error)")
        }, onChange: { [weak self] snapshot in
            MainActor.assumeIsolated {
                guard let self else { return }
                let changed = self.snapshot.tags != snapshot.tags
                self.snapshot = snapshot
                if changed { self.writeTagFile() }
            }
        })
    }

    /// Keeps the Share Extension's tags current.
    func writeTagFile() {
        guard let tagFile, let entries = try? db.writer.read({ try Queries.tagEntries($0) }) else { return }
        tagFile.write(entries)
    }

    // MARK: Writes

    /// Takes shares from the Share Extension into the Inbox. Runs on launch, on foreground and before each sync.
    public func ingestCaptures() {
        guard let captures, let media else { return }
        if !captures.ingest(into: store, media: media).isEmpty { syncSoon() }
    }

    /// Whether `addCaptures` can keep files: false when the app runs without a captures folder.
    public var acceptsMedia: Bool { captures != nil && media != nil }

    /// Leaves captures as the Share Extension does (moving each `media` file in), then takes them in, so a drop or
    /// paste on the Mac files links and media exactly as a share does. Returns the items stored.
    @discardableResult
    public func addCaptures(_ pending: [(PendingCapture, URL?)]) -> [Item] {
        guard let captures, let media else { return [] }
        for (capture, file) in pending {
            do { try captures.add(capture, media: file) } catch { print("Nook could not keep capture \(capture.id): \(error)") }
        }
        let stored = captures.ingest(into: store, media: media, calendar: calendar)
        if !stored.isEmpty { syncSoon() }
        return stored
    }

    public func toggleDone(_ item: Item) { perform { try $0.toggleDone(item.id) } }

    public func setQuadrant(_ id: String, _ q: Quadrant) { perform { try $0.setQuadrant(id, q) } }

    public func capture(_ text: String, asTask: Bool = false) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        perform { try $0.capture(text, asTask: asTask) }
    }

    /// Captures a task into `quadrant`; `today` also blocks the next free half hour on today's plan.
    public func captureTask(_ text: String, quadrant: Quadrant, today: Bool = false, now: Date = Date()) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        perform { try $0.addTask(title: text, quadrant: quadrant, today: today ? now : nil, calendar: calendar) }
    }

    /// Captures text to a pill's destination: the Inbox, a Do, Plan or Today task, or a note filed in Notes. The first
    /// line is the title and the rest the body; `tags` join the ones typed as `#tag`.
    public func capture(_ text: String, to destination: CaptureDestination, tags: [String] = [], now: Date = Date()) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if destination == .note {
            perform { try $0.captureNote(text, tags: tags) }
        } else if let q = destination.taskQuadrant {
            let (title, body, typed) = Store.typed(text)
            perform { try $0.addTask(title: title, body: body, quadrant: q, tags: typed + tags,
                                     today: destination == .today ? now : nil, calendar: calendar) }
        } else {
            perform { try $0.capture(text, tags: tags) }
        }
    }

    /// Edits an item's title and body.
    public func edit(_ id: String, title: String, body: String) { perform { try $0.edit(id, title: title, body: body) } }

    /// Writes the selected day's note.
    public func setDayNote(_ body: String) {
        let date = dayString(selectedDate, calendar: calendar)
        perform { try $0.setDayNote(date, body: body) }
    }

    /// Adds a task to the selected day's plan: Do when the day is today, else Plan, blocked on the first free
    /// half hour (from now today, from 09:00 on a later day).
    public func addTaskToSelectedDay(_ text: String, now: Date = Date()) {
        let isToday = calendar.isDate(selectedDate, inSameDayAs: now)
        let at = isToday ? now : calendar.date(bySettingHour: 9, minute: 0, second: 0, of: selectedDate) ?? selectedDate
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        perform { try $0.addTask(title: text, quadrant: isToday ? .do : .plan, today: at, calendar: calendar) }
    }

    /// Schedules a task at `start`, replacing its other blocks; nil clears its schedule.
    public func schedule(_ id: String, at start: Date?, minutes: Int = 30) {
        perform { try $0.schedule(id, at: start, minutes: minutes, calendar: calendar) }
    }

    /// The next free start for a task on `day`: from `now` today, from 09:00 on any other day. The task's own blocks
    /// don't count, since scheduling replaces them.
    public func freeSlot(on day: Date, now: Date = Date(), minutes: Int = 30, for id: String) -> Date? {
        let taken = ((try? db.writer.read { [calendar] in try Queries.blocks($0, date: dayString(day, calendar: calendar)) }) ?? []).filter { $0.itemId != id }
        let c = calendar.dateComponents([.hour, .minute], from: now)
        let from = calendar.isDate(day, inSameDayAs: now) ? (c.hour ?? 9) * 60 + (c.minute ?? 0) : 9 * 60
        return Block.freeStart(in: taken, from: from, minutes: minutes)
            .flatMap { calendar.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: day) }
    }

    /// Creates a blank note and returns its id.
    public func newNote() -> String? {
        var id: String?
        perform { id = try $0.addNote(title: "Untitled").id }
        return id
    }

    /// Writes the Scratchpad's text (the editor calls it after a pause in typing).
    public func setScratchpad(_ body: String) { perform { try $0.setScratchpad(body) } }

    /// Turns the Scratchpad's text into a note in Notes and clears the pad. Returns the note's id.
    @discardableResult
    public func moveScratchpadToNotes() -> String? {
        var id: String?
        perform { id = try $0.moveScratchpadToNotes()?.id }
        return id
    }

    /// Files an item out of the Inbox.
    public func file(_ id: String) { perform { try $0.file(id) } }

    /// Files items out of the Inbox in one pass. Returns how many left; `undoFile` puts them all back.
    @discardableResult
    public func file(_ ids: [String]) -> Int {
        var filed: [(String, Millis)] = []
        perform { store in
            for id in ids {
                guard let at = try store.item(id)?.inboxAt else { continue }
                try store.file(id)
                filed.append((id, at))
            }
        }
        lastFiled = filed
        return filed.count
    }

    /// Files every saved (non-task) item out of the Inbox. Returns how many; `undoFile` puts them back.
    @discardableResult
    public func fileAllSaved() -> Int {
        let ids = (try? db.writer.read { try Queries.inbox($0) })?.saved.map(\.id) ?? []
        return file(ids)
    }

    /// What the last batch move-out filed, with where each sat in the Inbox, until it's undone.
    var lastFiled: [(id: String, inboxAt: Millis)] = []
    public var canUndoFile: Bool { !lastFiled.isEmpty }

    /// Puts back what the last batch move-out filed.
    public func undoFile() {
        let filed = lastFiled
        lastFiled = []
        perform { store in for (id, at) in filed { try store.unfile(id, inboxAt: at) } }
    }

    /// Deletes every done task (only the Inbox's when `inboxOnly`), soft so it syncs. Returns how many.
    /// `undoDelete` brings them all back.
    @discardableResult
    public func clearCompleted(inboxOnly: Bool = false) -> Int {
        var ids: [String] = []
        perform { ids = try $0.clearCompleted(inboxOnly: inboxOnly) }
        lastDeleted = ids
        return ids.count
    }

    /// Moves a text entry to Notes (`.note`) or a note to the Library (`.text`).
    public func move(_ id: String, to kind: Kind) { perform { try $0.move(id, to: kind) } }

    /// Deletes an item (soft, so it syncs). `undoDelete` brings it back.
    public func delete(_ id: String) {
        perform { try $0.delete(id) }
        lastDeleted = [id]
    }

    /// Deletes several items in one pass; `undoDelete` brings them all back.
    public func delete(_ ids: [String]) {
        perform { store in for id in ids { try store.delete(id) } }
        lastDeleted = ids
    }

    /// What the last delete or Clear removed, until it's undone.
    public private(set) var lastDeleted: [String] = []
    public var canUndoDelete: Bool { !lastDeleted.isEmpty }

    /// Restores what the last delete or Clear removed.
    public func undoDelete() {
        let ids = lastDeleted
        lastDeleted = []
        perform { store in for id in ids { try store.restore(id) } }
    }

    /// Restores one soft-deleted item.
    public func restore(_ id: String) {
        lastDeleted.removeAll { $0 == id }
        perform { try $0.restore(id) }
    }

    /// Replaces an item's tags.
    public func setTags(_ id: String, _ tags: [String]) { perform { try $0.setTags(id, tags) } }

    /// Points a link at a new URL; the server fetches its preview again.
    public func setURL(_ id: String, _ url: String) { perform { try $0.setURL(id, url) } }

    /// Asks the server to fetch a link's preview again.
    public func refreshPreview(_ id: String) { perform { try $0.refreshPreview(id) } }

    /// Adds a title-only block to the selected day at `start` (minutes after midnight). Returns its id.
    @discardableResult
    public func addBlock(title: String, start: Int, minutes: Int = 30) -> String? {
        let date = dayString(selectedDate, calendar: calendar)
        var id: String?
        perform { id = try $0.addBlock(title: title, date: date, start: start, minutes: minutes).id }
        return id
    }

    /// Renames a title-only block and/or sets a block's length.
    public func editBlock(_ id: String, title: String? = nil, minutes: Int? = nil) {
        perform { try $0.editBlock(id, title: title, minutes: minutes) }
    }

    public func deleteBlock(_ id: String) { perform { try $0.deleteBlock(id) } }

    /// Replaces an item's body, as when a checklist box is ticked in a note.
    public func updateBody(_ id: String, _ body: String) {
        perform { store in
            guard var item = try store.item(id), item.body != body else { return }
            item.body = body
            try store.save(item)
        }
    }

    func perform(_ write: (Store) throws -> Void) {
        do { try write(store) } catch { print("Nook write failed: \(error)") }
        syncSoon()
    }

    // MARK: Reads on demand

    public func item(_ id: String) -> Item? { try? store.item(id) }

    public func backlinks(_ id: String) -> [Item] {
        (try? db.writer.read { try Queries.backlinks($0, to: id) }) ?? []
    }

    /// Items carrying `tag`, newest edit first. Reads `snapshot` so views showing it follow every write.
    public func tagged(_ tag: String) -> [Item] {
        _ = snapshot.tags
        return (try? db.writer.read { try Queries.tagged($0, tag) }) ?? []
    }

    /// Title and body matches, newest first: 6 for the palette, more (say 50) for a search screen.
    public func search(_ text: String, limit: Int = 6, sourceText: Bool = true) -> [Item] {
        (try? db.writer.read { try Queries.search($0, text, limit: limit, sourceText: sourceText) }) ?? []
    }

    /// An image or video item's file: the local copy kept since capture, else a cached download through
    /// `GET /v1/media/:key`. Nil offline, signed out, or when the item has no media.
    public func mediaFile(for item: Item) async -> URL? {
        if let local = media?.file(for: item.id) { return ArchivedImage.repair(local) }
        guard let key = item.meta["mediaKey"]?.stringValue, let client else { return nil }
        guard let caches = try? FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else { return nil }
        let dst = caches.appendingPathComponent("Nook/Media", isDirectory: true).appendingPathComponent(item.id)
        if FileManager.default.fileExists(atPath: dst.path) { return ArchivedImage.repair(dst) }
        do {
            try await client.downloadMedia(key: key, to: dst)
            return ArchivedImage.repair(dst)
        } catch {
            print("Nook could not load media \(key): \(error)")
            return nil
        }
    }

    // MARK: Sync

    public var serverURL: String {
        get { settings.serverURL.absoluteString }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespaces)
            settings.serverURL = trimmed.isEmpty ? SyncSettings.defaultServer : (URL(string: trimmed) ?? SyncSettings.defaultServer)
            configureSync()
        }
    }

    public var accessClientId: String {
        get { settings.clientId ?? "" }
        set { settings.clientId = newValue.trimmingCharacters(in: .whitespaces); configureSync() }
    }

    public var accessClientSecret: String {
        get { settings.clientSecret ?? "" }
        set { settings.clientSecret = newValue.trimmingCharacters(in: .whitespaces); configureSync() }
    }

    /// Picks credentials (Google login first, then the service token) and restarts the sync loop.
    public func configureSync() {
        settings.shareWithExtension()
        loop?.cancel()
        engine = nil
        client = nil
        if oauth.server != settings.serverURL {
            oauth = OAuthClient(server: settings.serverURL, store: settings.secrets)
        }
        let tokens = oauth.tokens
        signedIn = tokens != nil
        account = tokens?.email
        let credentials: Credentials? = tokens != nil ? .oauth(oauth) : settings.serviceToken
        connected = credentials != nil
        guard let credentials, networking else {
            syncStatus = connected ? .idle : .off
            return
        }
        let client = APIClient(baseURL: settings.serverURL, credentials: credentials)
        self.client = client
        let engine = SyncEngine(db: db, client: client, captures: captures, media: media)
        self.engine = engine
        loop = Task { [weak self] in
            while !Task.isCancelled {
                let status = await engine.sync()
                guard !Task.isCancelled else { return }
                self?.apply(status)
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    func syncSoon() {
        guard let engine else { return }
        Task { [weak self] in
            let status = await engine.sync()
            self?.apply(status)
        }
    }

    /// A round now, for Sync Now and pull to refresh; returns when it ends.
    public func syncNow() async {
        guard let engine else { return configureSync() }
        syncStatus = .syncing
        apply(await engine.sync())
    }

    func apply(_ status: SyncStatus) {
        syncStatus = status
        if status == .signedOut, signedIn { configureSync() }
    }

    // MARK: Sign-in

    /// Runs the Access login (Google). `authenticate` opens the URL (a web sheet on iPhone, the default
    /// browser on Mac) and returns the callback URL on `callbackScheme`.
    public func signIn(authenticate: @MainActor (_ url: URL, _ callbackScheme: String) async throws -> URL) async {
        guard networking, !signingIn else { return }
        signingIn = true
        authError = nil
        defer { signingIn = false }
        do {
            let pending = try await oauth.prepareSignIn()
            let callback = try await authenticate(pending.authorizeURL, OAuthClient.callbackScheme)
            try await oauth.completeSignIn(pending, callback: callback)
            configureSync()
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Closed the sheet: stay signed out quietly.
        } catch is CancellationError {
            // Cancelled while waiting for the browser.
        } catch APIError.offline, is URLError {
            authError = "Can't reach the server."
        } catch {
            authError = "Sign-in failed: \(error)"
        }
    }

    /// Forgets the Google login and returns to signed out.
    public func signOut() {
        let old = oauth.signOut()
        configureSync()
        if networking, let old {
            let oauth = self.oauth
            Task { await oauth.revoke(old) }
        }
    }
}
