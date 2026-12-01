import Foundation

/// Incremental parser for Lindy's tagged stream format (PRD 7.3).
/// Feed raw text deltas; get events. Partial text events carry the *full* body so far,
/// so applying them is idempotent.
nonisolated struct BlockStreamParser {
    struct Hole: Equatable, Sendable { var term: String; var teaser: String }

    struct BlockOp: Equatable, Sendable {
        var seq: Int
        var isReplace: Bool
        var after: String?      // alias, "prev", or nil
        var targetID: String?   // alias for replace
        var kind: String
        var style: String
        var language: String
        var level: Int
        var body: String
    }

    enum Event: Equatable, Sendable {
        case reply(String, done: Bool)
        case meta(title: String, subtitle: String, glyph: String)
        case block(BlockOp, done: Bool)
        case rabbitHoles([Hole])
        case summary(String)
        case sparks([String])
    }

    private struct Open { var name: String; var attrs: [String: String]; var seq: Int }

    private var buffer = ""
    private var open: Open?
    private var nextSeq = 0

    mutating func feed(_ chunk: String) -> [Event] {
        buffer += chunk
        return drain(final: false)
    }

    /// Stream ended. An unterminated element is kept as an incomplete (but final) block.
    mutating func finish() -> [Event] {
        var events = drain(final: true)
        if let o = open {
            events += emit(o, body: buffer, done: true)
            buffer = ""
            open = nil
        }
        return events
    }

    private mutating func drain(final: Bool) -> [Event] {
        var events: [Event] = []
        while true {
            if let o = open {
                let closer = "</\(o.name)>"
                if let r = buffer.range(of: closer) {
                    let body = String(buffer[..<r.lowerBound])
                    buffer.removeSubrange(..<r.upperBound)
                    events += emit(o, body: body, done: true)
                    open = nil
                    continue
                }
                // Not closed yet: stream a partial, holding back a possible partial closing tag.
                var visible = buffer
                if let lt = buffer.lastIndex(of: "<"), !buffer[lt...].contains(">") {
                    visible = String(buffer[..<lt])
                }
                if !visible.isEmpty { events += emit(o, body: visible, done: false) }
                break
            } else {
                guard let lt = buffer.firstIndex(of: "<") else { buffer = ""; break }
                buffer.removeSubrange(..<lt)
                guard let gt = buffer.firstIndex(of: ">") else { break }
                let inner = String(buffer[buffer.index(after: buffer.startIndex)..<gt])
                buffer.removeSubrange(...gt)
                if inner.hasPrefix("/") || inner.isEmpty { continue }
                let selfClosing = inner.hasSuffix("/")
                let tag = selfClosing ? String(inner.dropLast()) : inner
                let name = String(tag.prefix { !$0.isWhitespace }).lowercased()
                let attrs = Self.parseAttrs(tag)
                if selfClosing {
                    if name == "meta" {
                        events.append(.meta(title: attrs["title"] ?? "", subtitle: attrs["subtitle"] ?? "", glyph: attrs["glyph"] ?? ""))
                    }
                    continue
                }
                guard ["reply", "insert", "replace", "rabbit_holes", "summary", "sparks"].contains(name) else { continue } // unknown tags ignored
                open = Open(name: name, attrs: attrs, seq: nextSeq)
                nextSeq += 1
            }
        }
        return events
    }

    private func emit(_ o: Open, body: String, done: Bool) -> [Event] {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        switch o.name {
        case "reply":
            return [.reply(trimmed, done: done)]
        case "insert", "replace":
            let op = BlockOp(
                seq: o.seq, isReplace: o.name == "replace",
                after: o.attrs["after"], targetID: o.attrs["id"],
                kind: o.attrs["kind"] ?? "paragraph", style: o.attrs["style"] ?? "",
                language: o.attrs["language"] ?? "", level: Int(o.attrs["level"] ?? "") ?? 2, body: done ? trimmed : body.trimmingLeadingWhitespace())
            return [.block(op, done: done)]
        case "rabbit_holes":
            guard done else { return [] }
            return [.rabbitHoles(Self.parseHoles(trimmed))]
        case "summary":
            return done ? [.summary(trimmed)] : []
        case "sparks":
            guard done else { return [] }
            return [.sparks(Self.parseStringArray(trimmed))]
        default:
            return []
        }
    }

    // MARK: helpers

    static func parseAttrs(_ tag: String) -> [String: String] {
        var out: [String: String] = [:]
        guard let re = try? NSRegularExpression(pattern: #"(\w+)\s*=\s*"([^"]*)""#) else { return out }
        let ns = tag as NSString
        for m in re.matches(in: tag, range: NSRange(location: 0, length: ns.length)) {
            out[ns.substring(with: m.range(at: 1)).lowercased()] = ns.substring(with: m.range(at: 2))
        }
        return out
    }

    static func parseHoles(_ json: String) -> [Hole] {
        guard let data = json.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return arr.compactMap { d in
            guard let t = d["term"] as? String else { return nil }
            return Hole(term: t, teaser: d["teaser"] as? String ?? "")
        }
    }

    static func parseStringArray(_ json: String) -> [String] {
        guard let data = json.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [String] else { return [] }
        return arr
    }
}

nonisolated extension String {
    func trimmingLeadingWhitespace() -> String {
        String(drop { $0.isWhitespace })
    }
}
