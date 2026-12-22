import Foundation
import GRDB

public enum Kind: String, Codable, CaseIterable, Sendable {
    case note, task, link, image, video, text, question
}

public enum Quadrant: String, Codable, CaseIterable, Sendable {
    case `do`, plan, delegate, drop

    public var name: String {
        switch self {
        case .do: "Do"
        case .plan: "Plan"
        case .delegate: "Delegate"
        case .drop: "Drop"
        }
    }

    public var why: String {
        switch self {
        case .do: "Urgent and important"
        case .plan: "Important, not urgent"
        case .delegate: "Urgent, not important"
        case .drop: "Neither"
        }
    }
}

public typealias Millis = Int64

public func nowMillis() -> Millis { Millis(Date().timeIntervalSince1970 * 1000) }

/// An Item as in docs/api.md.
public struct Item: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "item"

    public var id: String
    public var kind: Kind
    public var title: String
    public var body: String
    public var meta: JSONObject
    public var quadrant: Quadrant?
    public var doneAt: Millis?
    public var inboxAt: Millis?
    public var createdAt: Millis
    public var updatedAt: Millis
    public var deletedAt: Millis?

    public init(
        id: String = newID(), kind: Kind, title: String, body: String = "", meta: JSONObject = [:],
        quadrant: Quadrant? = nil, doneAt: Millis? = nil, inboxAt: Millis? = nil,
        createdAt: Millis = nowMillis(), updatedAt: Millis? = nil, deletedAt: Millis? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.body = body
        self.meta = meta
        self.quadrant = kind == .task ? quadrant : nil
        self.doneAt = doneAt
        self.inboxAt = inboxAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.deletedAt = deletedAt
    }

    public var isDone: Bool { doneAt != nil }

    public var question: QuestionMeta? {
        get { kind == .question ? meta.decode(QuestionMeta.self) : nil }
        set { if let newValue { meta.merge(newValue) } }
    }

    /// Tags kept in `meta.tags` (a client convention, not in the contract yet).
    public var tags: [String] {
        if case .array(let a)? = meta["tags"] { a.compactMap(\.stringValue) } else { [] }
    }

    /// First line of the body, used as the secondary line in rows.
    public var subtitle: String {
        body.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
    }

    /// `meta.day` for day notes.
    public var day: String? { meta["day"]?.stringValue }
    public var url: String? { meta["url"]?.stringValue }
}

public struct QuestionMeta: Codable, Hashable, Sendable {
    public struct Answer: Codable, Hashable, Sendable {
        public var choice: Int?
        public var text: String?
        public var at: Millis
        public init(choice: Int? = nil, text: String? = nil, at: Millis) {
            self.choice = choice
            self.text = text
            self.at = at
        }
    }

    public var agent: String
    public var choices: [String]
    public var recommended: Int
    public var context: String?
    public var answer: Answer?

    public init(agent: String, choices: [String], recommended: Int = 0, context: String? = nil, answer: Answer? = nil) {
        self.agent = agent
        self.choices = choices
        self.recommended = recommended
        self.context = context
        self.answer = answer
    }

    /// What the owner said, as shown in the Answered group.
    public var answerText: String? {
        guard let answer else { return nil }
        if let t = answer.text, !t.isEmpty { return t }
        if let c = answer.choice, choices.indices.contains(c) { return choices[c] }
        return nil
    }
}

/// A day planner block.
public struct Block: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "block"

    public var id: String
    public var date: String
    public var startMin: Int
    public var endMin: Int
    public var itemId: String?
    public var title: String
    public var updatedAt: Millis
    public var deletedAt: Millis?

    public init(id: String = newID(), date: String, startMin: Int, endMin: Int, itemId: String? = nil,
                title: String, updatedAt: Millis = nowMillis(), deletedAt: Millis? = nil) {
        self.id = id
        self.date = date
        self.startMin = startMin
        self.endMin = endMin
        self.itemId = itemId
        self.title = title
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

/// A mention from one item to another; written by the server only.
public struct MentionLink: Codable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "link"
    public var fromId: String
    public var toId: String
    public var createdAt: Millis

    public init(fromId: String, toId: String, createdAt: Millis = nowMillis()) {
        self.fromId = fromId
        self.toId = toId
        self.createdAt = createdAt
    }
}

public func newID() -> String { UUID().uuidString.lowercased() }

/// `YYYY-MM-DD` in the current calendar.
public func dayString(_ date: Date, calendar: Calendar = .current) -> String {
    let c = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}
