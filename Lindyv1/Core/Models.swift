import Foundation
import SwiftData

nonisolated enum BlockKind: String, Codable, CaseIterable, Sendable {
    case heading, paragraph, callout
    case keyTerms = "key_terms"
    case timeline, diagram, comparison, quote, math, code
    case imagePrompt = "image_prompt"
    case rabbitHoles = "rabbit_holes"

    /// Kinds whose body is plain text and can stream word by word.
    var streamsText: Bool {
        switch self {
        case .heading, .paragraph, .quote, .math, .code, .diagram: return true
        default: return false
        }
    }
}

nonisolated struct BlockPayload: Codable, Hashable, Sendable {
    struct Item: Codable, Hashable {
        var a: String = ""   // term / date / term
        var b: String = ""   // definition / title / teaser
        var c: String = ""   // timeline text
    }
    var text: String = ""
    var level: Int = 2
    var style: String = ""
    var title: String = ""
    var attribution: String = ""
    var language: String = ""
    var items: [Item] = []
    var columns: [String] = []
    var rows: [[String]] = []
}

@Model final class Notebook {
    @Attribute(.unique) var id: UUID
    var title: String
    var icon: String
    var accentRaw: String
    var sortIndex: Double
    @Relationship(deleteRule: .cascade, inverse: \Page.notebook) var pages: [Page] = []
    var createdAt: Date
    var updatedAt: Date

    init(title: String, icon: String = "book.closed", accent: AccentToken = .indigo, sortIndex: Double = 0) {
        self.id = UUID()
        self.title = title
        self.icon = icon
        self.accentRaw = accent.rawValue
        self.sortIndex = sortIndex
        self.createdAt = .now
        self.updatedAt = .now
    }

    var accent: AccentToken {
        get { AccentToken(rawValue: accentRaw) ?? .indigo }
        set { accentRaw = newValue.rawValue }
    }
    var topLevelPages: [Page] {
        pages.filter { $0.parent == nil }.sorted { $0.sortIndex < $1.sortIndex }
    }
}

@Model final class Page {
    @Attribute(.unique) var id: UUID
    var notebook: Notebook?
    var parent: Page?
    @Relationship(deleteRule: .cascade, inverse: \Page.parent) var children: [Page] = []
    var title: String
    var subtitle: String
    var glyph: String
    var sortIndex: Double
    var depth: Int
    var summary: String
    @Relationship(deleteRule: .cascade, inverse: \Block.page) var blocks: [Block] = []
    @Relationship(deleteRule: .cascade, inverse: \ChatMessage.page) var messages: [ChatMessage] = []
    var lastOpenedAt: Date?
    var createdAt: Date
    var updatedAt: Date

    init(title: String, notebook: Notebook?, parent: Page?, sortIndex: Double = 0) {
        self.id = UUID()
        self.title = title
        self.subtitle = ""
        self.glyph = "sparkles"
        self.sortIndex = sortIndex
        self.depth = (parent?.depth ?? -1) + 1
        self.summary = ""
        self.notebook = notebook
        self.parent = parent
        self.createdAt = .now
        self.updatedAt = .now
    }

    var sortedBlocks: [Block] { blocks.sorted { $0.sortIndex < $1.sortIndex } }
    var sortedChildren: [Page] { children.sorted { $0.sortIndex < $1.sortIndex } }
    var sortedMessages: [ChatMessage] { messages.sorted { $0.createdAt < $1.createdAt } }

    /// Ancestors from the top-level topic down to (not including) this page.
    var ancestors: [Page] {
        var chain: [Page] = []
        var cursor = parent
        while let p = cursor { chain.insert(p, at: 0); cursor = p.parent }
        return chain
    }
    var hasChangedSinceOpened: Bool {
        guard let opened = lastOpenedAt else { return !blocks.isEmpty }
        return updatedAt > opened.addingTimeInterval(1)
    }
    var descendantCount: Int { children.reduce(children.count) { $0 + $1.descendantCount } }
}

@Model final class Block {
    @Attribute(.unique) var id: UUID
    var page: Page?
    var sortIndex: Double
    var kindRaw: String
    var payloadData: Data
    var historyData: Data
    var revision: Int
    var updatedAt: Date

    init(kind: BlockKind, payload: BlockPayload, sortIndex: Double) {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.payloadData = (try? JSONEncoder().encode(payload)) ?? Data()
        self.historyData = (try? JSONEncoder().encode([BlockPayload]())) ?? Data()
        self.sortIndex = sortIndex
        self.revision = 1
        self.updatedAt = .now
    }

    var kind: BlockKind {
        get { BlockKind(rawValue: kindRaw) ?? .paragraph }
        set { kindRaw = newValue.rawValue }
    }
    var payload: BlockPayload {
        get { (try? JSONDecoder().decode(BlockPayload.self, from: payloadData)) ?? BlockPayload() }
        set { payloadData = (try? JSONEncoder().encode(newValue)) ?? payloadData }
    }
    var history: [BlockPayload] {
        (try? JSONDecoder().decode([BlockPayload].self, from: historyData)) ?? []
    }

    /// Short alias the model uses to refer to this block (PRD 7.3).
    var alias: String { "b_" + id.uuidString.prefix(4).lowercased() }

    /// Replace content, keeping the last N versions.
    func revise(to new: BlockPayload) {
        var h = history
        h.append(payload)
        if h.count > AppConfig.sectionHistoryLimit { h.removeFirst(h.count - AppConfig.sectionHistoryLimit) }
        historyData = (try? JSONEncoder().encode(h)) ?? historyData
        payload = new
        revision += 1
        updatedAt = .now
    }
}

@Model final class ChatMessage {
    @Attribute(.unique) var id: UUID
    var page: Page?
    var roleRaw: String
    var text: String
    var anchorBlockID: UUID?
    var touchedBlockIDs: [UUID]
    var createdAt: Date

    init(role: String, text: String, anchorBlockID: UUID? = nil) {
        self.id = UUID()
        self.roleRaw = role
        self.text = text
        self.anchorBlockID = anchorBlockID
        self.touchedBlockIDs = []
        self.createdAt = .now
    }
    var isUser: Bool { roleRaw == "user" }
}
