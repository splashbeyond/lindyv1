import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Environment(LessonController.self) private var lesson
    @Namespace private var zoomNS
    @State private var width: CGFloat = 390

    var body: some View {
        @Bindable var app = app
        let p = app.sidebarProgress
        GeometryReader { geo in
            let panel = geo.size.width * Layout.sidebarWidthFraction
            ZStack(alignment: .leading) {
                // Page + pill
                ZStack(alignment: .bottom) {
                    NavigationStack(path: $app.path) {
                        HomeView()
                            .navigationDestination(for: UUID.self) { id in
                                PageScreen(id: id, zoomNS: zoomNS)
                                    .navigationTransition(.zoom(sourceID: id, in: zoomNS))
                            }
                    }
                    ChatPill()
                }
                .clipShape(.rect(cornerRadius: p * Radius.xl, style: .continuous))
                .scaleEffect(1 - 0.06 * p, anchor: .trailing)
                .offset(x: p * panel * 0.25)
                .overlay {
                    Color.black.opacity(0.28 * p)
                        .clipShape(.rect(cornerRadius: p * Radius.xl, style: .continuous))
                        .allowsHitTesting(p > 0.01)
                        .onTapGesture { withAnimation(.snappy) { app.sidebarOpen = false } }
                }

                // Edge swipe to open (only where the system back swipe is not needed)
                if p < 0.01 && app.path.count <= 1 {
                    Color.clear.frame(width: Spacing.lg).contentShape(.rect)
                        .gesture(DragGesture(minimumDistance: 8)
                            .onChanged { app.sidebarProgress = min(1, max(0, $0.translation.width / panel)) }
                            .onEnded { v in
                                let open = v.predictedEndTranslation.width > panel * 0.4
                                withAnimation(.snappy) { app.sidebarOpen = open }
                            })
                }

                // Sidebar
                SidebarView()
                    .frame(width: panel)
                    .background(.regularMaterial)
                    .clipShape(.rect(bottomTrailingRadius: Radius.xl, topTrailingRadius: Radius.xl, style: .continuous))
                    .offset(x: -panel * (1 - p))
                    .allowsHitTesting(p > 0.5)
                    .gesture(DragGesture(minimumDistance: 12)
                        .onChanged { app.sidebarProgress = min(1, max(0, 1 + $0.translation.width / panel)) }
                        .onEnded { v in withAnimation(.snappy) { app.sidebarOpen = v.predictedEndTranslation.width > -panel * 0.4 } })
                    .accessibilityHidden(p < 0.5)
            }
        }
        .ignoresSafeArea()
        .background(Color.paper.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: app.path)
        .sheet(isPresented: $app.showMap) { CuriosityMapView() }
        .sheet(isPresented: $app.showSettings) { SettingsView() }
        .sheet(isPresented: $app.showNewNotebook) { NewNotebookSheet() }
        .sheet(item: $app.holePreview) { preview in HoleSheet(preview: preview) }
    }
}

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Environment(LessonController.self) private var lesson
    @Environment(AppSettings.self) private var settings
    @Query private var pages: [Page]

    private let examples = ["Why is the sky blue?", "How do vaccines train the immune system?", "What was the Library of Alexandria?",
                            "How does a black hole evaporate?", "Why do we dream?", "How did the Roman concrete last 2,000 years?"]

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.lg) {
                Spacer(minLength: Spacing.huge)
                Text("Lindy").lindyText(.display)
                Text("What are you curious about?").lindyText(.title).multilineTextAlignment(.center)
                Text("Ask anything. A living page writes itself, and every tangent can become its own page.")
                    .lindyText(.bodySmall).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                VStack(spacing: Spacing.xs) {
                    ForEach(examples, id: \.self) { q in
                        Button { lesson.startTopic(q, app: app, context: context) } label: {
                            Text(q).lindyText(.ui)
                                .padding(.horizontal, Layout.chipPadding)
                                .frame(minHeight: Layout.minTarget)
                                .glassEffect(.regular.interactive(), in: .capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, Spacing.sm)
                if settings.isDemo {
                    Label("Demo mode: add an OpenRouter key in Settings for real lessons.", systemImage: "info.circle")
                        .lindyText(.meta).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .padding(.top, Spacing.md)
                }
                Color.clear.frame(height: Layout.bottomInset)
            }
            .padding(.horizontal, Layout.sideMargin)
            .frame(maxWidth: .infinity)
        }
        .background(Color.paper)
        .toolbar { ToolbarItem(placement: .topBarLeading) { SidebarButton() } }
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct HoleSheet: View {
    let preview: HolePreview
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var app
    @Environment(LessonController.self) private var lesson
    @State private var tapped = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("Rabbit hole").lindyText(.overline).foregroundStyle(.secondary)
            Text(preview.term).lindyText(.title)
            Text(preview.teaser).lindyText(.bodySmall).foregroundStyle(.secondary)
            Spacer(minLength: Spacing.xs)
            Button {
                tapped += 1
                dismiss()
                if let page = Store.page(preview.fromPageID, in: context) {
                    lesson.goDeeper(term: preview.term, from: page, app: app, context: context)
                }
            } label: {
                Label("Go deeper", systemImage: "arrow.down.right").lindyText(.ui)
                    .frame(maxWidth: .infinity, minHeight: Layout.minTarget)
            }
            .buttonStyle(.glassProminent)
        }
        .padding(Spacing.lg)
        .presentationDetents([.height(250)])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.impact(weight: .light), trigger: tapped)
    }
}
