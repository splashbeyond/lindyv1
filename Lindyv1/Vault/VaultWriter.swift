import Foundation

/// Writes the notebook as an Obsidian-compatible Markdown vault (PRD 6.3).
/// Prototype: one-way (app to files). The folder is rebuilt per notebook, debounced.
@MainActor enum VaultWriter {
    static var root: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(AppConfig.vaultFolderName, isDirectory: true)
    }

    private static var pending: [UUID: Task<Void, Never>] = [:]

    static func scheduleSync(_ notebook: Notebook) {
        let id = notebook.id
        pending[id]?.cancel()
        pending[id] = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            if Task.isCancelled { return }
            sync(notebook)
        }
    }

    static func sync(_ notebook: Notebook) {
        let fm = FileManager.default
        let folder = root.appendingPathComponent(safeName(notebook.title), isDirectory: true)
        try? fm.removeItem(at: folder)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let meta = "---\nlindy_id: \(notebook.id.uuidString)\ntype: notebook\nicon: \(notebook.icon)\naccent: \(notebook.accentRaw)\n---\n\n# \(notebook.title)\n"
        try? meta.write(to: folder.appendingPathComponent("_notebook.md"), atomically: true, encoding: .utf8)
        let titles = Set(notebook.pages.map { $0.title.lowercased() })
        write(pages: notebook.topLevelPages, into: folder, notebook: notebook, titles: titles)
    }

    private static func write(pages: [Page], into folder: URL, notebook: Notebook, titles: Set<String>) {
        let fm = FileManager.default
        var used = Set<String>()
        for page in pages {
            var name = safeName(page.title)
            var n = 2
            while used.contains(name.lowercased()) { name = safeName(page.title) + " \(n)"; n += 1 }
            used.insert(name.lowercased())
            let file = folder.appendingPathComponent(name + ".md")
            try? markdown(for: page, titles: titles).write(to: file, atomically: true, encoding: .utf8)
            if !page.children.isEmpty {
                let sub = folder.appendingPathComponent(name, isDirectory: true)
                try? fm.createDirectory(at: sub, withIntermediateDirectories: true)
                write(pages: page.sortedChildren, into: sub, notebook: notebook, titles: titles)
            }
        }
    }

    static func safeName(_ s: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>#^[]")
        let cleaned = s.components(separatedBy: bad).joined().trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Untitled" : String(cleaned.prefix(80))
    }

    // MARK: Markdown

    static func markdown(for page: Page, titles: Set<String>? = nil) -> String {
        let known = titles ?? Set((page.notebook?.pages ?? []).map { $0.title.lowercased() })
        let iso = ISO8601DateFormatter()
        var out = "---\nlindy_id: \(page.id.uuidString)\n"
        if let p = page.parent { out += "parent: \"[[\(p.title)]]\"\n" }
        out += "notebook: \(page.notebook?.title ?? "")\ntags: [lindy]\ncreated: \(iso.string(from: page.createdAt))\nupdated: \(iso.string(from: page.updatedAt))\n---\n\n"
        out += "# \(page.title)\n"
        if !page.subtitle.isEmpty { out += "*\(page.subtitle)*\n" }
        for b in page.sortedBlocks {
            out += "\n<!-- lindy:block id=\(b.id.uuidString.prefix(8).lowercased()) kind=\(b.kindRaw)\(b.payload.style.isEmpty ? "" : " style=\(b.payload.style)") -->\n"
            out += render(b, known: known) + "\n"
        }
        return out
    }

    private static func render(_ b: Block, known: Set<String>) -> String {
        let p = b.payload
        func inline(_ s: String) -> String { links(in: s, known: known) }
        switch b.kind {
        case .heading: return (p.level == 3 ? "### " : "## ") + p.text
        case .paragraph: return inline(p.text)
        case .callout:
            let t = ["did_you_know": "tip", "analogy": "example", "warning": "warning"][p.style] ?? "note"
            let body = inline(p.text).split(separator: "\n", omittingEmptySubsequences: false).map { "> " + $0 }.joined(separator: "\n")
            return "> [!\(t)] \(p.title)\n\(body)"
        case .keyTerms: return p.items.map { "- **\($0.a)**: \($0.b)" }.joined(separator: "\n")
        case .timeline:
            return "| When | Event | Details |\n|---|---|---|\n" + p.items.map { "| \($0.a) | \($0.b) | \($0.c) |" }.joined(separator: "\n")
        case .diagram: return "```mermaid\n\(p.text)\n```"
        case .comparison:
            let head = "| " + p.columns.joined(separator: " | ") + " |\n|" + p.columns.map { _ in "---" }.joined(separator: "|") + "|\n"
            return head + p.rows.map { "| " + $0.joined(separator: " | ") + " |" }.joined(separator: "\n")
        case .quote:
            return "> " + p.text + (p.attribution.isEmpty ? "" : "\n> — " + p.attribution)
        case .math: return "$$\n\(p.text)\n$$"
        case .code: return "```\(p.language)\n\(p.text)\n```"
        case .imagePrompt: return "> [!info] Image idea: \(p.title)\n> \(p.text)"
        case .rabbitHoles:
            return "## Rabbit holes\n" + p.items.map { known.contains($0.a.lowercased()) ? "- [[\($0.a)]]" : "- **\($0.a)**: \($0.b)" }.joined(separator: "\n")
        }
    }

    /// `[[term]]` becomes a wikilink when a page with that title exists, otherwise bold.
    static func links(in text: String, known: Set<String>) -> String {
        guard let re = try? NSRegularExpression(pattern: #"\[\[([^\]|]+)(?:\|([^\]]+))?\]\]"#) else { return text }
        let ns = text as NSString
        var out = ""
        var cursor = 0
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            let target = ns.substring(with: m.range(at: 1))
            let shown = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : target
            out += known.contains(target.lowercased()) ? (shown == target ? "[[\(target)]]" : "[[\(target)|\(shown)]]") : "**\(shown)**"
            cursor = m.range.location + m.range.length
        }
        return out + ns.substring(from: cursor)
    }
}
