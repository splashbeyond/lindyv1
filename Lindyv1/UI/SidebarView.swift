import SwiftUI
import SwiftData

struct SidebarView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Query(sort: \Notebook.sortIndex) private var notebooks: [Notebook]
    @Query private var allPages: [Page]
    @State private var search = ""
    @State private var renaming: Page?
    @State private var renameText = ""

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: Spacing.sm) {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search", text: $search).lindyText(.ui).textInputAutocapitalization(.never).autocorrectionDisabled()
                    if !search.isEmpty { Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) } }
                }
                .padding(.horizontal, Spacing.sm)
                .frame(height: Layout.minTarget)
                .glassEffect(.regular, in: .capsule)
                Button { app.showNewNotebook = true } label: {
                    Label("New notebook", systemImage: "plus").lindyText(.ui)
                        .frame(maxWidth: .infinity, minHeight: Layout.minTarget)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, SafeArea.top + Spacing.xs)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.lg) {
                    if search.isEmpty {
                        ForEach(notebooks) { nb in NotebookSection(notebook: nb, renaming: $renaming, renameText: $renameText) }
                    } else {
                        searchResults
                    }
                }
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.md)
            }

            Divider()
            HStack {
                Button { withAnimation(.snappy) { app.sidebarOpen = false }; app.showMap = true } label: {
                    Label("Curiosity map", systemImage: "point.3.connected.trianglepath.dotted").lindyText(.ui)
                }
                Spacer()
                Button { app.showSettings = true } label: { Image(systemName: "gearshape").frame(width: Layout.minTarget, height: Layout.minTarget) }
                    .accessibilityLabel("Settings")
            }
            .padding(.horizontal, Spacing.md)
            .frame(height: Layout.minTarget + Spacing.sm)
            .padding(.bottom, SafeArea.bottom)
        }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $renameText)
            Button("Save") {
                if let p = renaming, !renameText.trimmingCharacters(in: .whitespaces).isEmpty {
                    p.title = renameText; p.updatedAt = .now
                    if let nb = p.notebook { VaultWriter.scheduleSync(nb) }
                }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    @ViewBuilder private var searchResults: some View {
        let q = search.lowercased()
        let hits = allPages.filter { p in
            p.title.lowercased().contains(q) || p.blocks.contains { ($0.payload.text).lowercased().contains(q) }
        }
        if hits.isEmpty {
            Text("No results").lindyText(.meta).foregroundStyle(.secondary).padding(Spacing.md)
        }
        ForEach(hits) { p in
            Button { app.open(p) } label: {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(p.title).lindyText(.ui)
                    Text((p.ancestors.map(\.title) + [p.notebook?.title ?? ""]).reversed().joined(separator: " · ")).lindyText(.meta).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: Layout.sidebarRow)
                .padding(.horizontal, Spacing.sm)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct NotebookSection: View {
    @Bindable var notebook: Notebook
    @Binding var renaming: Page?
    @Binding var renameText: String
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: notebook.icon).foregroundStyle(notebook.accent.color)
                Text(notebook.title).lindyText(.overline).foregroundStyle(.secondary)
                Spacer()
                Button {
                    let p = Store.newPage(title: "New topic", notebook: notebook, parent: nil, in: context)
                    app.open(p)
                } label: { Image(systemName: "plus").frame(width: Layout.minTarget, height: Layout.minTarget - Spacing.xs) }
                    .accessibilityLabel("New topic in \(notebook.title)")
            }
            .padding(.horizontal, Spacing.sm)
            .contextMenu {
                Button("Delete notebook", systemImage: "trash", role: .destructive) {
                    context.delete(notebook); try? context.save()
                }
            }
            ForEach(notebook.topLevelPages) { page in
                PageRow(page: page, depth: 0, renaming: $renaming, renameText: $renameText)
            }
        }
    }
}

private struct PageRow: View {
    let page: Page
    let depth: Int
    @Binding var renaming: Page?
    @Binding var renameText: String
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app

    var body: some View {
        let isOpen = app.expanded.contains(page.id)
        let isCurrent = app.currentPageID == page.id
        let accent = (page.notebook?.accent ?? .indigo).color
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Spacing.xs) {
                Button {
                    withAnimation(.spring(duration: 0.3)) {
                        if isOpen { app.expanded.remove(page.id) } else { app.expanded.insert(page.id) }
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .foregroundStyle(.secondary)
                        .opacity(page.children.isEmpty ? 0 : 1)
                        .frame(width: Spacing.lg, height: Layout.sidebarRow)
                }
                .buttonStyle(.plain)
                .disabled(page.children.isEmpty)
                Button { app.open(page) } label: {
                    HStack(spacing: Spacing.xs) {
                        Text(page.title).lindyText(.ui).lineLimit(1).foregroundStyle(isCurrent ? accent : .primary)
                        Spacer(minLength: Spacing.xs)
                        if page.hasChangedSinceOpened && !isCurrent { Circle().fill(accent).frame(width: 7, height: 7) }
                        if !page.children.isEmpty { Text("\(page.children.count)").lindyText(.meta).foregroundStyle(.secondary) }
                    }
                    .frame(minHeight: Layout.sidebarRow)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, CGFloat(depth) * Layout.sidebarIndent)
            .padding(.horizontal, Spacing.sm)
            .background(isCurrent ? accent.opacity(0.1) : .clear, in: .rect(cornerRadius: Radius.md, style: .continuous))
            .overlay(alignment: .leading) {
                if depth > 0 { Rectangle().fill(Color.secondary.opacity(0.2)).frame(width: 1).padding(.leading, CGFloat(depth) * Layout.sidebarIndent + Spacing.xs) }
            }
            .contextMenu {
                Button("Rename", systemImage: "pencil") { renameText = page.title; renaming = page }
                Button("New subtopic", systemImage: "arrow.down.right") {
                    let c = Store.newPage(title: "New subtopic", notebook: page.notebook!, parent: page, in: context)
                    app.open(c)
                }
                ShareLink(item: VaultWriter.markdown(for: page)) { Label("Share", systemImage: "square.and.arrow.up") }
                Button("Delete", systemImage: "trash", role: .destructive) {
                    app.path.removeAll { $0 == page.id }
                    Store.delete(page, in: context)
                }
            }
            if isOpen {
                ForEach(page.sortedChildren) { child in
                    PageRow(page: child, depth: depth + 1, renaming: $renaming, renameText: $renameText)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}
