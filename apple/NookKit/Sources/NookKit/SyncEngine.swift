import Foundation
import GRDB

public enum SyncStatus: Equatable, Sendable {
    case off
    case idle
    case syncing
    case offline
    /// The Google login ended (refresh rejected); the app shows signed out.
    case signedOut
    case failed(String)
}

/// Pushes queued local rows, then pulls `/v1/changes` from the stored cursor. Last write wins on `updatedAt`.
public actor SyncEngine {
    let db: AppDatabase
    let client: APIClient
    public private(set) var status: SyncStatus = .idle

    public init(db: AppDatabase, client: APIClient) {
        self.db = db
        self.client = client
    }

    /// One full round. Network failures leave the queue intact for the next round.
    @discardableResult
    public func sync() async -> SyncStatus {
        status = .syncing
        do {
            try await push()
            try await pull()
            status = .idle
        } catch APIError.offline {
            status = .offline
        } catch OAuthError.signedOut {
            status = .signedOut
        } catch {
            status = .failed(String(describing: error))
        }
        return status
    }

    public func cursor() throws -> String? {
        try db.writer.read { try SyncState.fetchOne($0, key: "cursor")?.value }
    }

    func push() async throws {
        let queue = try await db.writer.read { try Pending.order(Column("queuedAt")).fetchAll($0) }
        for p in queue {
            switch p.entity {
            case .item:
                guard let item = try await db.writer.read({ try Item.fetchOne($0, key: p.id) }) else { try drop(p); continue }
                do {
                    try await storeAccepted(item: client.put(item), for: p)
                } catch APIError.conflict(let data) {
                    try storeAccepted(item: decodeConflict(data, as: Item.self), for: p)
                }
            case .block:
                guard let block = try await db.writer.read({ try Block.fetchOne($0, key: p.id) }) else { try drop(p); continue }
                do {
                    try await storeAccepted(block: client.put(block), for: p)
                } catch APIError.conflict(let data) {
                    try storeAccepted(block: decodeConflict(data, as: Block.self), for: p)
                }
            case .answer:
                let body = (p.payload?.data(using: .utf8)).flatMap { try? JSONDecoder().decode(AnswerBody.self, from: $0) } ?? AnswerBody()
                do {
                    try await storeAccepted(item: client.answer(p.id, body: body), for: p)
                } catch APIError.http(let code, _) where code == 404 || code == 400 {
                    try drop(p) // question gone or already answered elsewhere; the pull brings the truth
                }
            }
        }
    }

    func pull() async throws {
        let changes = try await client.changes(since: try cursor())
        try await db.writer.write { db in
            let pendingIDs = Set(try Pending.fetchAll(db).map(\.id))
            for item in changes.items {
                // A newer local edit still queued wins; the next push sends it.
                if pendingIDs.contains(item.id), let local = try Item.fetchOne(db, key: item.id), local.updatedAt > item.updatedAt { continue }
                try item.save(db)
                try Pending.filter(Column("id") == item.id).deleteAll(db)
            }
            for block in changes.blocks {
                if pendingIDs.contains(block.id), let local = try Block.fetchOne(db, key: block.id), local.updatedAt > block.updatedAt { continue }
                try block.save(db)
                try Pending.filter(Column("id") == block.id).deleteAll(db)
            }
            // `links` is the full current set for every item in `items`: replace theirs.
            let fromIDs = changes.items.map(\.id)
            if !fromIDs.isEmpty { try MentionLink.filter(fromIDs.contains(Column("fromId"))).deleteAll(db) }
            for link in changes.links { try link.save(db) }
            try SyncState(key: "cursor", value: changes.cursor).save(db)
        }
    }

    /// Stores the server's row unless the row was edited again while the request was in flight.
    func storeAccepted(item: Item?, for p: Pending) throws {
        try db.writer.write { db in
            guard try !Self.requeued(db, p) else { return }
            if let item { try item.save(db) }
            try p.delete(db)
        }
    }

    func storeAccepted(block: Block?, for p: Pending) throws {
        try db.writer.write { db in
            guard try !Self.requeued(db, p) else { return }
            if let block { try block.save(db) }
            try p.delete(db)
        }
    }

    static func requeued(_ db: Database, _ p: Pending) throws -> Bool {
        let current = try Pending.fetchOne(db, key: ["entity": p.entity.rawValue, "id": p.id])
        return current.map { $0.queuedAt != p.queuedAt } ?? false
    }

    func drop(_ p: Pending) throws {
        _ = try db.writer.write { try p.delete($0) }
    }
}
