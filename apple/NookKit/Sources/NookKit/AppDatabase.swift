import Foundation
import GRDB

/// The local GRDB database. The apps read only from here; sync fills it in the background.
public final class AppDatabase: Sendable {
    public let writer: any DatabaseWriter

    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    /// An on-disk database in Application Support.
    public static func onDisk(name: String = "nook.sqlite") throws -> AppDatabase {
        let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Nook", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return try AppDatabase(DatabasePool(path: dir.appendingPathComponent(name).path))
    }

    public static func inMemory() throws -> AppDatabase {
        try AppDatabase(DatabaseQueue())
    }

    static var migrator: DatabaseMigrator {
        var m = DatabaseMigrator()
        m.registerMigration("v1") { db in
            try db.create(table: "item") { t in
                t.primaryKey("id", .text)
                t.column("kind", .text).notNull().indexed()
                t.column("title", .text).notNull()
                t.column("body", .text).notNull().defaults(to: "")
                t.column("meta", .text).notNull().defaults(to: "{}")
                t.column("quadrant", .text)
                t.column("doneAt", .integer)
                t.column("inboxAt", .integer).indexed()
                t.column("createdAt", .integer).notNull()
                t.column("updatedAt", .integer).notNull()
                t.column("deletedAt", .integer)
            }
            try db.create(table: "block") { t in
                t.primaryKey("id", .text)
                t.column("date", .text).notNull().indexed()
                t.column("startMin", .integer).notNull()
                t.column("endMin", .integer).notNull()
                t.column("itemId", .text)
                t.column("title", .text).notNull()
                t.column("updatedAt", .integer).notNull()
                t.column("deletedAt", .integer)
            }
            try db.create(table: "link") { t in
                t.column("fromId", .text).notNull()
                t.column("toId", .text).notNull().indexed()
                t.column("createdAt", .integer).notNull()
                t.primaryKey(["fromId", "toId"])
            }
            // Rows changed locally and not yet accepted by the server.
            try db.create(table: "pending") { t in
                t.column("entity", .text).notNull() // item | block (v2 dropped `answer`)
                t.column("id", .text).notNull()
                t.column("payload", .text) // unused since v2
                t.column("queuedAt", .integer).notNull()
                t.primaryKey(["entity", "id"])
            }
            try db.create(table: "syncState") { t in
                t.primaryKey("key", .text)
                t.column("value", .text)
            }
        }
        // Agent questions are retired: drop cached ones and any answers still queued.
        m.registerMigration("v2-drop-questions") { db in
            try db.execute(sql: "DELETE FROM pending WHERE entity = 'answer'")
            try db.execute(sql: "DELETE FROM link WHERE fromId IN (SELECT id FROM item WHERE kind = 'question') OR toId IN (SELECT id FROM item WHERE kind = 'question')")
            try db.execute(sql: "DELETE FROM item WHERE kind = 'question'")
        }
        return m
    }
}

/// A queued local change.
public struct Pending: Codable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "pending"
    public enum Entity: String, Codable, Sendable { case item, block }
    public var entity: Entity
    public var id: String
    public var payload: String?
    public var queuedAt: Millis
}

struct SyncState: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "syncState"
    var key: String
    var value: String?
}
