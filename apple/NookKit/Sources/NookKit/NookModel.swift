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
    public var dayNote: Item?
    public var notes: [Item] = []
    public var library: [Item] = []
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
    @ObservationIgnored let settings: SyncSettings
    @ObservationIgnored var engine: SyncEngine?
    @ObservationIgnored var loop: Task<Void, Never>?

    public init(db: AppDatabase, settings: SyncSettings = SyncSettings(), now: Date = Date()) {
        self.db = db
        self.store = Store(db)
        self.settings = settings
        self.selectedDate = now
        observe()
        configureSync()
    }

    /// The model the apps launch with. `-uitest` gives a fresh seeded in-memory database.
    public static func launch(seedIfEmpty: Bool) -> NookModel {
        let args = ProcessInfo.processInfo.arguments
        do {
            if args.contains("-uitest") {
                let db = try AppDatabase.inMemory()
                try SampleData.load(into: db)
                return NookModel(db: db, settings: SyncSettings(tokens: NoTokens()))
            }
            let db = try AppDatabase.onDisk()
            if seedIfEmpty, try SampleData.isEmpty(db) { try SampleData.load(into: db) }
            return NookModel(db: db)
        } catch {
            fatalError("Could not open the Nook database: \(error)")
        }
    }

    public var weekDates: [Date] {
        let start = calendar.dateInterval(of: .weekOfYear, for: selectedDate)?.start ?? selectedDate
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    func observe() {
        let date = dayString(selectedDate, calendar: calendar)
        let week = weekDates.map { dayString($0, calendar: calendar) }
        let observation = ValueObservation.tracking { db -> Snapshot in
            var s = Snapshot()
            s.inbox = try Queries.inbox(db)
            s.matrix = try Queries.matrix(db)
            s.blocks = try Queries.blocks(db, date: date)
            s.blockItems = Dictionary(uniqueKeysWithValues: try Queries.items(db, ids: s.blocks.compactMap(\.itemId)).map { ($0.id, $0) })
            s.busyDates = try Queries.busyDates(db, dates: week)
            s.dayNote = try Queries.dayNote(db, date: date)
            s.notes = try Queries.notes(db)
            s.library = try Queries.library(db)
            return s
        }
        cancellable = observation.start(in: db.writer, scheduling: .immediate, onError: { error in
            print("Nook observation failed: \(error)")
        }, onChange: { [weak self] snapshot in
            MainActor.assumeIsolated { self?.snapshot = snapshot }
        })
    }

    // MARK: Writes

    public func answer(_ item: Item, choice: Int? = nil, text: String? = nil) {
        perform { try $0.answer(item.id, choice: choice, text: text) }
    }

    public func toggleDone(_ item: Item) { perform { try $0.toggleDone(item.id) } }

    public func setQuadrant(_ id: String, _ q: Quadrant) { perform { try $0.setQuadrant(id, q) } }

    public func capture(_ text: String, asTask: Bool = false) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        perform { try $0.capture(text, asTask: asTask) }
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

    public func search(_ text: String) -> [Item] {
        (try? db.writer.read { try Queries.search($0, text) }) ?? []
    }

    // MARK: Sync

    public var syncConfigured: Bool { engine != nil }

    public var serverURL: String {
        get { settings.serverURL?.absoluteString ?? "" }
        set { settings.serverURL = URL(string: newValue.trimmingCharacters(in: .whitespaces)); configureSync() }
    }

    public var accessClientId: String {
        get { settings.clientId ?? "" }
        set { settings.clientId = newValue.trimmingCharacters(in: .whitespaces); configureSync() }
    }

    public var accessClientSecret: String {
        get { settings.clientSecret ?? "" }
        set { settings.clientSecret = newValue.trimmingCharacters(in: .whitespaces); configureSync() }
    }

    public func configureSync() {
        loop?.cancel()
        guard let client = settings.client() else {
            engine = nil
            syncStatus = .off
            return
        }
        let engine = SyncEngine(db: db, client: client)
        self.engine = engine
        loop = Task { [weak self] in
            while !Task.isCancelled {
                let status = await engine.sync()
                self?.syncStatus = status
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    func syncSoon() {
        guard let engine else { return }
        Task { [weak self] in
            let status = await engine.sync()
            self?.syncStatus = status
        }
    }
}

/// No client secret: sync stays off (UI tests).
struct NoTokens: TokenStore {
    func load() -> String? { nil }
    func save(_ token: String?) {}
}
