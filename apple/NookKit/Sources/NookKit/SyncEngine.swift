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
    let captures: PendingCaptures?
    let media: LocalMedia?
    public private(set) var status: SyncStatus = .idle

    /// `captures` are taken into the Inbox before each round; `media` holds files still to upload.
    public init(db: AppDatabase, client: APIClient, captures: PendingCaptures? = nil, media: LocalMedia? = nil) {
        self.db = db
        self.client = client
        self.captures = captures
        self.media = media
    }

    /// One full round. Network failures leave the queue intact for the next round.
    @discardableResult
    public func sync() async -> SyncStatus {
        status = .syncing
        if let captures, let media { captures.ingest(into: Store(db), media: media) }
        do {
            try await push()
            try await pull()
            if try await queueLinkPreviews() > 0 { try await push() }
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

    /// Pushes the queue without pulling: the Share Extension's upload from a throwaway database.
    public func pushOnly() async throws { try await push() }

    public func cursor() throws -> String? {
        try db.writer.read { try SyncState.fetchOne($0, key: "cursor")?.value }
    }

    /// Links saved before the server fetched previews have no `meta.previewAt`: push them unchanged once,
    /// so the server fills the preview in. Returns how many it queued.
    func queueLinkPreviews() async throws -> Int {
        try await db.writer.write { db in
            let links = try Item.filter(sql: """
                deletedAt IS NULL AND kind = 'link' AND json_extract(meta, '$.previewAt') IS NULL
                AND id NOT IN (SELECT id FROM pending)
                """).fetchAll(db)
            for item in links { try Pending(entity: .item, id: item.id, payload: nil, queuedAt: item.updatedAt).save(db) }
            return links.count
        }
    }

    func push() async throws {
        let queue = try await db.writer.read { try Pending.order(Column("queuedAt")).fetchAll($0) }
        for p in queue {
            switch p.entity {
            case .item:
                guard var item = try await db.writer.read({ try Item.fetchOne($0, key: p.id) }) else { try drop(p); continue }
                item = try await uploadMedia(item)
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
            }
        }
    }

    /// An image or video captured on this device has no `mediaKey` yet: upload its local copy first and record
    /// the key locally, so a failed upload leaves the row queued and a later round never uploads it twice.
    func uploadMedia(_ item: Item) async throws -> Item {
        guard [.image, .video].contains(item.kind), item.meta["mediaKey"] == nil,
              let file = media?.file(for: item.id) else { return item }
        let mime = item.meta["mime"]?.stringValue ?? "application/octet-stream"
        let uploaded = try await client.uploadMedia(file: file, mime: mime)
        return try await db.writer.write { db in
            var current = try Item.fetchOne(db, key: item.id) ?? item
            current.meta["mediaKey"] = .string(uploaded.mediaKey)
            current.meta["bytes"] = .number(Double(uploaded.bytes))
            current.meta["mime"] = .string(uploaded.mime)
            try current.save(db)
            return current
        }
    }

    func pull() async throws {
        let changes = try await client.changes(since: try cursor())
        try await db.writer.write { db in
            let pendingIDs = Set(try Pending.fetchAll(db).map(\.id))
            for item in changes.items {
                // Agent questions are retired: drop any the server still sends, and their local copies.
                if item.kind == .question { try Item.deleteOne(db, key: item.id); continue }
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
