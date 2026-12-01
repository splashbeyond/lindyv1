import Foundation
import SwiftData
import Observation

enum ChatMode: String, CaseIterable, Identifiable {
    case ask = "Ask", deeper = "Go deeper", simpler = "Rewrite simpler", detailed = "Rewrite more detailed", visual = "Rewrite more visual"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .ask: "text.bubble"
        case .deeper: "arrow.down.right.circle"
        case .simpler: "textformat.size.smaller"
        case .detailed: "text.append"
        case .visual: "photo.on.rectangle.angled"
        }
    }
}

/// Runs one lesson request at a time and applies the tagged stream to SwiftData.
@Observable @MainActor final class LessonController {
    var isStreaming = false
    var writingPageID: UUID?
    var skeleton = false
    var sparks: [String] = []
    var sparksStamp = Date()
    var errorMessage: String?
    var completionTick = 0          // drives the success haptic
    var revisedBlockIDs: Set<UUID> = []

    private var task: Task<Void, Never>?
    private var generation = 0
    let settings: AppSettings

    init(settings: AppSettings) { self.settings = settings }

    func stop() {
        task?.cancel()
    }

    func send(intent: LessonIntent, text: String, page: Page, anchor: Block?, context: ModelContext) {
        task?.cancel()
        generation += 1
        let gen = generation
        errorMessage = nil
        sparks = []
        isStreaming = true
        writingPageID = page.id

        let userMsg = ChatMessage(role: "user", text: text, anchorBlockID: anchor?.id)
        userMsg.page = page
        context.insert(userMsg)
        let reply = ChatMessage(role: "assistant", text: "")
        reply.page = page
        context.insert(reply)

        let request = makeRequest(intent: intent, text: text, page: page, anchor: anchor)
        let streamer = settings.makeStreamer()
        let applier = StreamApplier(page: page, context: context, reply: reply)

        task = Task { [weak self] in
            var parser = BlockStreamParser()
            do {
                for try await chunk in streamer.stream(request) {
                    let events = Self.coalesce(parser.feed(chunk))
                    for e in events { applier.apply(e, controller: self) }
                }
            } catch is CancellationError {
            } catch {
                self?.errorMessage = error.localizedDescription
            }
            for e in parser.finish() { applier.apply(e, controller: self) }
            self?.finish(gen: gen, page: page, reply: reply, applier: applier, context: context)
        }
    }

    private func finish(gen: Int, page: Page, reply: ChatMessage, applier: StreamApplier, context: ModelContext) {
        reply.touchedBlockIDs = applier.touched
        if reply.text.isEmpty { reply.text = errorMessage ?? "Done." }
        page.updatedAt = .now
        page.notebook?.updatedAt = .now
        try? context.save()
        if let nb = page.notebook { VaultWriter.scheduleSync(nb) }
        guard gen == generation else { return }
        isStreaming = false
        writingPageID = nil
        skeleton = false
        sparksStamp = .now
        completionTick += 1
    }

    /// Within one network chunk, keep only the last partial for each element.
    private static func coalesce(_ events: [BlockStreamParser.Event]) -> [BlockStreamParser.Event] {
        var out: [BlockStreamParser.Event] = []
        for e in events {
            if let last = out.last {
                switch (last, e) {
                case (.reply(_, false), .reply): out.removeLast()
                case (.block(let a, false), .block(let b, _)) where a.seq == b.seq: out.removeLast()
                default: break
                }
            }
            out.append(e)
        }
        return out
    }

    private func makeRequest(intent: LessonIntent, text: String, page: Page, anchor: Block?) -> LessonRequest {
        let blocks = page.sortedBlocks
        let outline = blocks.map { b -> String in
            let p = b.payload
            let start = (p.text.isEmpty ? (p.title.isEmpty ? p.items.map(\.a).joined(separator: ", ") : p.title) : p.text)
            return "\(b.alias) | \(b.kindRaw) | \(String(start.prefix(120)).replacingOccurrences(of: "\n", with: " "))"
        }
        let neighbors = (page.parent?.children.filter { $0.id != page.id } ?? []).map(\.title) + page.children.map(\.title)
        let recent = page.sortedMessages.dropLast(2).suffix(AppConfig.recentChatCount).map { (role: $0.roleRaw, text: $0.text) }
        return LessonRequest(
            intent: intent, userMessage: text,
            notebookTitle: page.notebook?.title ?? "",
            pageTitle: page.title,
            trail: page.ancestors.map { "\($0.title): \($0.summary)" },
            neighbors: neighbors, outline: outline,
            anchor: anchor.map { $0.payload.text.isEmpty ? $0.payload.title : $0.payload.text },
            anchorAlias: anchor?.alias,
            recentChat: Array(recent), deep: settings.useDeep)
    }
}

/// Applies parser events to one page. Block ids in the stream are short aliases.
@MainActor final class StreamApplier {
    let page: Page
    let context: ModelContext
    let reply: ChatMessage
    private(set) var touched: [UUID] = []
    private var seqBlocks: [Int: Block] = [:]
    private var originals: [Int: BlockPayload] = [:]
    private var lastInserted: Block?

    init(page: Page, context: ModelContext, reply: ChatMessage) {
        self.page = page; self.context = context; self.reply = reply
    }

    func apply(_ event: BlockStreamParser.Event, controller: LessonController?) {
        switch event {
        case .reply(let text, _):
            reply.text = text
        case .meta(let title, let subtitle, let glyph):
            if page.parent == nil, !title.isEmpty { page.title = title }
            if !subtitle.isEmpty { page.subtitle = subtitle }
            if !glyph.isEmpty { page.glyph = glyph }
        case .block(let op, let done):
            applyBlock(op, done: done, controller: controller)
        case .rabbitHoles(let holes):
            let payload = BlockPayload(items: holes.map { .init(a: $0.term, b: $0.teaser) })
            if let existing = page.blocks.first(where: { $0.kind == .rabbitHoles }) {
                existing.payload = payload
            } else {
                let b = Block(kind: .rabbitHoles, payload: payload, sortIndex: (page.blocks.map(\.sortIndex).max() ?? 0) + 1)
                b.page = page
                context.insert(b)
            }
        case .summary(let s):
            page.summary = s
        case .sparks(let s):
            controller?.sparks = s
        }
        page.updatedAt = .now
    }

    private func applyBlock(_ op: BlockStreamParser.BlockOp, done: Bool, controller: LessonController?) {
        let kind = BlockKind(rawValue: op.kind) ?? .paragraph
        if op.isReplace, let target = resolve(op.targetID) {
            if originals[op.seq] == nil { originals[op.seq] = target.payload; seqBlocks[op.seq] = target }
            if done {
                let (k, payload) = Self.build(kind: kind, op: op)
                let original = originals[op.seq] ?? target.payload
                target.payload = original
                target.kind = k
                target.revise(to: payload)
                touch(target); controller?.revisedBlockIDs.insert(target.id)
                controller?.skeleton = false
            } else if kind.streamsText {
                var p = target.payload; p.text = op.body; target.payload = p
            }
            return
        }
        // insert (or replace with an unknown target: treat as insert)
        if let block = seqBlocks[op.seq] {
            if done {
                let (k, payload) = Self.build(kind: kind, op: op)
                block.kind = k; block.payload = payload
                controller?.skeleton = false
            } else if kind.streamsText {
                var p = block.payload; p.text = op.body; block.payload = p
            }
            return
        }
        guard done || kind.streamsText else { controller?.skeleton = true; return }
        let (k, payload) = Self.build(kind: kind, op: op)
        let block = Block(kind: k, payload: payload, sortIndex: sortIndex(after: op.after))
        block.page = page
        context.insert(block)
        seqBlocks[op.seq] = block
        lastInserted = block
        touch(block)
        if done { controller?.skeleton = false }
    }

    private func touch(_ b: Block) { if !touched.contains(b.id) { touched.append(b.id) } }

    private func resolve(_ alias: String?) -> Block? {
        guard let alias else { return nil }
        if alias == "prev" { return lastInserted }
        let key = alias.lowercased().replacingOccurrences(of: "b_", with: "")
        return page.blocks.first { $0.id.uuidString.lowercased().hasPrefix(key) && key.count >= 4 }
    }

    private func sortIndex(after alias: String?) -> Double {
        let sorted = page.sortedBlocks.filter { $0.kind != .rabbitHoles }
        let holes = page.blocks.first(where: { $0.kind == .rabbitHoles })
        if let alias, let anchor = (alias == "prev" ? lastInserted : resolve(alias)) {
            let next = page.sortedBlocks.first { $0.sortIndex > anchor.sortIndex }
            return next.map { (anchor.sortIndex + $0.sortIndex) / 2 } ?? anchor.sortIndex + 1
        }
        let top = sorted.last?.sortIndex ?? 0
        if let h = holes { return (top + h.sortIndex) / 2 }
        return top + 1
    }

    /// Malformed JSON becomes a paragraph with the raw text (PRD 7.3).
    static func build(kind: BlockKind, op: BlockStreamParser.BlockOp) -> (BlockKind, BlockPayload) {
        let body = op.body
        func json() -> Any? { try? JSONSerialization.jsonObject(with: Data(body.utf8)) }
        func fallback() -> (BlockKind, BlockPayload) { (.paragraph, BlockPayload(text: body)) }
        switch kind {
        case .heading: return (.heading, BlockPayload(text: body, level: op.level == 3 ? 3 : 2))
        case .paragraph, .math, .diagram, .quote: return (kind, BlockPayload(text: body))
        case .code: return (.code, BlockPayload(text: body, language: op.language))
        case .callout:
            guard let d = json() as? [String: Any] else { return fallback() }
            return (.callout, BlockPayload(text: d["text"] as? String ?? "", style: op.style.isEmpty ? "insight" : op.style, title: d["title"] as? String ?? ""))
        case .keyTerms:
            guard let a = json() as? [[String: Any]] else { return fallback() }
            return (.keyTerms, BlockPayload(items: a.map { .init(a: $0["term"] as? String ?? "", b: $0["definition"] as? String ?? "") }))
        case .timeline:
            guard let a = json() as? [[String: Any]] else { return fallback() }
            return (.timeline, BlockPayload(items: a.map { .init(a: $0["date"] as? String ?? "", b: $0["title"] as? String ?? "", c: $0["text"] as? String ?? "") }))
        case .comparison:
            guard let d = json() as? [String: Any], let cols = d["columns"] as? [String], let rows = d["rows"] as? [[String]] else { return fallback() }
            return (.comparison, BlockPayload(columns: cols, rows: rows))
        case .imagePrompt:
            guard let d = json() as? [String: Any] else { return fallback() }
            return (.imagePrompt, BlockPayload(text: d["caption"] as? String ?? "", title: d["query"] as? String ?? ""))
        case .rabbitHoles:
            let holes = BlockStreamParser.parseHoles(body)
            return (.rabbitHoles, BlockPayload(items: holes.map { .init(a: $0.term, b: $0.teaser) }))
        }
    }
}

extension LessonController {
    /// Open the subtopic for `term` if it exists, otherwise create it and start writing.
    func goDeeper(term: String, from page: Page, app: AppState, context: ModelContext) {
        if let existing = Store.existing(titled: term, from: page) { app.open(existing); return }
        guard let nb = page.notebook else { return }
        let child = Store.newPage(title: term, notebook: nb, parent: page, in: context)
        app.open(child)
        send(intent: .createPage, text: "Write a page about \(term) as a subtopic of \(page.title).", page: child, anchor: nil, context: context)
    }

    func startTopic(_ text: String, app: AppState, context: ModelContext) {
        let notebooks = (try? context.fetch(FetchDescriptor<Notebook>(sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
        let nb = notebooks.first { $0.id == app.activeNotebookID } ?? Store.ensureNotebook(in: context)
        let page = Store.newPage(title: text, notebook: nb, parent: nil, in: context)
        app.open(page)
        send(intent: .createPage, text: text, page: page, anchor: nil, context: context)
    }
}
