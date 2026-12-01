import SwiftUI
import SwiftData

struct PageScreen: View {
    let id: UUID
    let zoomNS: Namespace.ID
    @Query private var pages: [Page]
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Environment(LessonController.self) private var lesson
    @State private var historyBlock: Block?

    init(id: UUID, zoomNS: Namespace.ID) {
        self.id = id
        self.zoomNS = zoomNS
        _pages = Query(filter: #Predicate<Page> { $0.id == id })
    }

    var body: some View {
        if let page = pages.first {
            content(page)
        } else {
            ContentUnavailableView("Page not found", systemImage: "doc")
        }
    }

    @ViewBuilder
    private func content(_ page: Page) -> some View {
        let accent = (page.notebook?.accent ?? .indigo).color
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Header(page: page, accent: accent, zoomNS: zoomNS)
                        .padding(.bottom, Spacing.xxl - Spacing.xs)
                    ForEach(page.sortedBlocks) { block in
                        BlockContainer(block: block, accent: accent, historyBlock: $historyBlock) { term in
                            lesson.goDeeper(term: term, from: page, app: app, context: context)
                        }
                        .id(block.id)
                        .padding(.bottom, block.kind == .paragraph ? Spacing.md : 0)
                        .contextMenu { blockMenu(block, page: page) }
                        .transition(.blurReplace.combined(with: .move(edge: .bottom)))
                    }
                    if page.blocks.isEmpty && (lesson.writingPageID == page.id) { SkeletonBlocks() }
                    else if lesson.skeleton && lesson.writingPageID == page.id { SkeletonBlocks().padding(.top, Spacing.md) }
                    if page.blocks.isEmpty && lesson.writingPageID != page.id {
                        emptyState(page)
                    }
                    if let err = lesson.errorMessage, lesson.writingPageID == nil {
                        Label(err, systemImage: "exclamationmark.triangle")
                            .lindyText(.meta).foregroundStyle(.red).padding(.top, Spacing.md)
                    }
                    Color.clear.frame(height: Layout.bottomInset)
                }
                .animation(.spring(duration: 0.45, bounce: 0.15), value: page.blocks.count)
                .frame(maxWidth: Layout.readingColumn, alignment: .leading)
                .padding(.horizontal, Layout.sideMargin)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { old, new in
                if new > old + 8, new > 160 { app.scrollTick += 1 }
            }
            .onChange(of: app.jumpTarget) { _, target in
                guard let target else { return }
                withAnimation(.snappy) { proxy.scrollTo(target, anchor: .center) }
                app.pulseBlockID = target
                app.jumpTarget = nil
                Task { try? await Task.sleep(for: .seconds(1.4)); app.pulseBlockID = nil }
            }
        }
        .background(Color.paper)
        .environment(\.openURL, OpenURLAction { url in
            guard let term = Inline.term(from: url) else { return .systemAction }
            let teaser = page.blocks.first { $0.kind == .rabbitHoles }?.payload.items
                .first { $0.a.caseInsensitiveCompare(term) == .orderedSame }?.b ?? "Explore \(term) on its own page."
            app.holePreview = HolePreview(term: term, teaser: teaser, fromPageID: page.id)
            return .handled
        })
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { SidebarButton() }
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: VaultWriter.markdown(for: page), subject: Text(page.title)) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Rewrite simpler", systemImage: "textformat.size.smaller") { rewrite(page, "simpler") }
                    Button("Rewrite more detailed", systemImage: "text.append") { rewrite(page, "more detailed") }
                    Button("Rewrite more visual", systemImage: "photo.on.rectangle.angled") { rewrite(page, "more visual") }
                    Divider()
                    Button("Delete page", systemImage: "trash", role: .destructive) {
                        app.path.removeAll { $0 == page.id }
                        Store.delete(page, in: context)
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .toolbarTitleDisplayMode(.inline)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: lesson.completionTick)
        .sheet(item: $historyBlock) { block in
            NavigationStack {
                ScrollView {
                    Text(block.history.last.map { $0.text.isEmpty ? $0.title : $0.text } ?? "No earlier version.")
                        .lindyText(.body).padding(Layout.sideMargin)
                }
                .navigationTitle("Previous version").navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium])
        }
        .onAppear { page.lastOpenedAt = .now }
    }

    @ViewBuilder
    private func blockMenu(_ block: Block, page: Page) -> some View {
        let text = block.payload.text.isEmpty ? block.payload.title : block.payload.text
        if !text.isEmpty {
            Button("Ask about this", systemImage: "text.bubble") {
                app.setAnchor(block, label: String(text.prefix(28)))
            }
            Button("Explain simpler", systemImage: "lightbulb") {
                lesson.send(intent: .explainSelection, text: "Explain this more simply.", page: page, anchor: block, context: context)
            }
        }
    }

    private func rewrite(_ page: Page, _ flavor: String) {
        lesson.send(intent: .rewrite, text: "Rewrite the page \(flavor).", page: page, anchor: nil, context: context)
    }

    private func emptyState(_ page: Page) -> some View {
        VStack(spacing: Spacing.sm) {
            Image(systemName: page.glyph).font(.largeTitle).foregroundStyle(.secondary)
            Text("An empty page").lindyText(.h3)
            Text("Ask something below and Lindy will start writing.").lindyText(.bodySmall).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.top, Spacing.xxl)
    }
}

// Pulses when the chat's "Jump to section" chip targets this block; shows the revised marker.
struct BlockContainer: View {
    let block: Block
    let accent: Color
    @Binding var historyBlock: Block?
    let onGoDeeper: (String) -> Void
    @Environment(AppState.self) private var app

    var body: some View {
        BlockView(block: block, accent: accent, onGoDeeper: onGoDeeper)
            .padding(.vertical, Spacing.xxs)
            .background(accent.opacity(app.pulseBlockID == block.id ? 0.14 : 0), in: .rect(cornerRadius: Radius.sm))
            .animation(.easeInOut(duration: 0.5), value: app.pulseBlockID)
            .overlay(alignment: .leading) {
                if block.revision > 1 {
                    Button { historyBlock = block } label: {
                        Capsule().fill(accent.opacity(0.6)).frame(width: 3)
                    }
                    .offset(x: -Spacing.sm)
                    .accessibilityLabel("Revised. Show previous version")
                }
            }
    }
}

// MARK: - Header

struct Header: View {
    let page: Page
    let accent: Color
    let zoomNS: Namespace.ID
    @Environment(AppState.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Breadcrumb(page: page, accent: accent)
            Text(page.title).lindyText(.display)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Spacing.sm)
                .accessibilityAddTraits(.isHeader)
            if !page.subtitle.isEmpty {
                Text(page.subtitle).lindyText(.lead).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Spacing.xs)
                    .transition(.opacity)
            }
            HStack(spacing: Spacing.sm) {
                Image(systemName: page.glyph).foregroundStyle(accent)
                Text("Updated \(page.updatedAt.formatted(.relative(presentation: .named)))").lindyText(.meta)
                Text("·")
                Text("Depth \(page.depth + 1)").lindyText(.meta)
                if page.descendantCount > 0 { Text("·"); Text("\(page.descendantCount) subtopics").lindyText(.meta) }
            }
            .foregroundStyle(.secondary)
            .padding(.top, Spacing.md)
            if !page.children.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.xs) {
                        ForEach(page.sortedChildren) { child in
                            Button { app.open(child) } label: {
                                Label(child.title, systemImage: child.glyph)
                                    .lindyText(.ui)
                                    .padding(.horizontal, Layout.chipPadding)
                                    .frame(height: Layout.chipHeight)
                                    .glassEffect(.regular.interactive(), in: .capsule)
                            }
                            .buttonStyle(.plain)
                            .matchedTransitionSource(id: child.id, in: zoomNS)
                        }
                    }
                    .padding(.vertical, Spacing.xxs)
                }
                .padding(.top, Spacing.lg)
            }
        }
        .padding(.top, Spacing.xs)
    }
}

struct Breadcrumb: View {
    let page: Page
    let accent: Color
    @Environment(AppState.self) private var app

    var body: some View {
        let chain = page.ancestors
        let shown = chain.count > 2 ? Array(chain.suffix(2)) : chain
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                if let nb = page.notebook {
                    Text(nb.title).lindyText(.overline).foregroundStyle(.secondary)
                    Chevron()
                }
                if chain.count > 2 { Text("…").lindyText(.overline).foregroundStyle(.secondary); Chevron() }
                ForEach(shown) { a in
                    Button { app.open(a) } label: { Text(a.title).lindyText(.overline).foregroundStyle(.secondary) }
                        .buttonStyle(.plain)
                    Chevron()
                }
                Text(page.title).lindyText(.overline).foregroundStyle(accent)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private struct Chevron: View {
        var body: some View { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary) }
    }
}

struct SidebarButton: View {
    @Environment(AppState.self) private var app
    var body: some View {
        Button { withAnimation(.snappy) { app.sidebarOpen = true } } label: {
            Image(systemName: "sidebar.leading")
        }
        .accessibilityLabel("Open sidebar")
    }
}
