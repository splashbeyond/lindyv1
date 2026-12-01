import SwiftUI
import SwiftData

@main struct LindyApp: App {
    let container: ModelContainer
    @State private var app = AppState()
    @State private var settings: AppSettings
    @State private var lesson: LessonController

    init() {
        FontRegistry.registerBundledFonts()
        let args = ProcessInfo.processInfo.arguments
        let inMemory = args.contains("-LindyFresh")
        let schema = Schema([Notebook.self, Page.self, Block.self, ChatMessage.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        container = try! ModelContainer(for: schema, configurations: config)
        let s = AppSettings()
        _settings = State(initialValue: s)
        _lesson = State(initialValue: LessonController(settings: s))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app).environment(settings).environment(lesson)
                .tint(AccentToken.indigo.color)
                .task { await bootstrap() }
        }
        .modelContainer(container)
    }

    /// Launch arguments let me drive screens from the command line for screenshots.
    @MainActor private func bootstrap() async {
        let ctx = container.mainContext
        let nb = Store.ensureNotebook(in: ctx)
        app.activeNotebookID = nb.id
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-LindyTopic"), i + 1 < args.count {
            lesson.startTopic(args[i + 1], app: app, context: ctx)
        }
        #if DEBUG
        func value(_ flag: String) -> String? { args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }
        try? await Task.sleep(for: .seconds(Double(value("-LindyWait") ?? "9") ?? 9))
        if let term = value("-LindyDeeper"), let id = app.currentPageID, let page = Store.page(id, in: ctx) {
            lesson.goDeeper(term: term, from: page, app: app, context: ctx)
            try? await Task.sleep(for: .seconds(Double(value("-LindyWait2") ?? "9") ?? 9))
        }
        if let n = value("-LindyJump").flatMap(Int.init), let id = app.currentPageID, let page = Store.page(id, in: ctx) {
            let blocks = page.sortedBlocks
            if blocks.indices.contains(n) { app.jumpTarget = blocks[n].id }
        }
        if let q = value("-LindyAsk"), let id = app.currentPageID, let page = Store.page(id, in: ctx) {
            lesson.send(intent: .ask, text: q, page: page, anchor: nil, context: ctx)
            try? await Task.sleep(for: .seconds(4))
            if let last = page.sortedMessages.last(where: { !$0.touchedBlockIDs.isEmpty })?.touchedBlockIDs.first { app.jumpTarget = last }
        }
        if args.contains("-LindyRewrite"), let id = app.currentPageID, let page = Store.page(id, in: ctx) {
            lesson.send(intent: .rewrite, text: "Rewrite the page simpler.", page: page, anchor: nil, context: ctx)
            try? await Task.sleep(for: .seconds(3))
            if let first = page.sortedBlocks.first(where: { $0.revision > 1 }) { app.jumpTarget = first.id }
        }
        if args.contains("-LindySidebar") { withAnimation(.snappy) { app.sidebarOpen = true } }
        if args.contains("-LindyMap") { app.showMap = true }
        if args.contains("-LindySettings") { app.showSettings = true }
        if args.contains("-LindyChat") { app.pillState = .expanded }
        #endif
    }
}
