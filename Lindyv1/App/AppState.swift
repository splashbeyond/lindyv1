import SwiftUI
import SwiftData
import Observation

struct HolePreview: Identifiable {
    let id = UUID()
    let term: String
    let teaser: String
    let fromPageID: UUID
}

enum PillState { case minimized, compact, expanded }

@Observable @MainActor final class AppState {
    var path: [UUID] = []
    var sidebarProgress: CGFloat = 0
    var sidebarOpen: Bool {
        get { sidebarProgress > 0.5 }
        set { sidebarProgress = newValue ? 1 : 0 }
    }
    var scrollTick = 0
    var jumpTarget: UUID?
    var pulseBlockID: UUID?
    var showMap = false
    var showSettings = false
    var showNewNotebook = false
    var pillState: PillState = .compact
    var anchorBlockID: UUID?
    var anchorLabel: String?
    var holePreview: HolePreview?
    var expanded: Set<UUID> = []
    var activeNotebookID: UUID?
    var draft = ""

    var currentPageID: UUID? { path.last }

    func setAnchor(_ block: Block, label: String) {
        anchorBlockID = block.id
        anchorLabel = label
        pillState = .compact
    }
    func clearAnchor() { anchorBlockID = nil; anchorLabel = nil }

    /// Open a page with its ancestor trail underneath, so swipe-back climbs the tree.
    func open(_ page: Page) {
        let trail = page.ancestors.map(\.id) + [page.id]
        withAnimation(.snappy) {
            path = trail
            sidebarOpen = false
            showMap = false
        }
        page.lastOpenedAt = .now
        activeNotebookID = page.notebook?.id ?? activeNotebookID
        for a in page.ancestors { expanded.insert(a.id) }
        clearAnchor()
    }

    func goHome() {
        withAnimation(.snappy) { path = []; sidebarOpen = false }
    }
}

// MARK: - Store operations

@MainActor enum Store {
    static func page(_ id: UUID, in context: ModelContext) -> Page? {
        try? context.fetch(FetchDescriptor<Page>(predicate: #Predicate { $0.id == id })).first
    }

    static func ensureNotebook(in context: ModelContext) -> Notebook {
        let all = (try? context.fetch(FetchDescriptor<Notebook>(sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
        if let first = all.first { return first }
        let nb = Notebook(title: "Curiosities", icon: "sparkles", accent: .indigo)
        context.insert(nb)
        return nb
    }

    @discardableResult
    static func newNotebook(title: String, icon: String, accent: AccentToken, in context: ModelContext) -> Notebook {
        let count = (try? context.fetchCount(FetchDescriptor<Notebook>())) ?? 0
        let nb = Notebook(title: title.isEmpty ? "Untitled notebook" : title, icon: icon, accent: accent, sortIndex: Double(count))
        context.insert(nb)
        return nb
    }

    static func newPage(title: String, notebook: Notebook, parent: Page?, in context: ModelContext) -> Page {
        let siblings = parent?.children ?? notebook.topLevelPages
        let p = Page(title: title, notebook: notebook, parent: parent, sortIndex: (siblings.map(\.sortIndex).max() ?? 0) + 1)
        context.insert(p)
        return p
    }

    /// Existing page with this title: children first, then anywhere in the notebook.
    static func existing(titled term: String, from page: Page) -> Page? {
        let key = term.lowercased()
        if let c = page.children.first(where: { $0.title.lowercased() == key }) { return c }
        return page.notebook?.pages.first { $0.title.lowercased() == key }
    }

    static func delete(_ page: Page, in context: ModelContext) {
        let nb = page.notebook
        context.delete(page)
        try? context.save()
        if let nb { VaultWriter.scheduleSync(nb) }
    }
}
