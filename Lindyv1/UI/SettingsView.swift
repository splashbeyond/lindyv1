import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var context

    var body: some View {
        @Bindable var s = settings
        NavigationStack {
            Form {
                Section {
                    SecureField("OpenRouter API key", text: $s.apiKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Toggle("Use demo writer (offline)", isOn: $s.forceDemo)
                    TextField("Fast model", text: $s.model).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Deep model", text: $s.deepModel).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Toggle("Prefer Deep model", isOn: $s.useDeep)
                } header: { Text("Model") } footer: {
                    Text(settings.isDemo ? "No key set, so Lindy writes demo pages offline." : "Pages are written by \(settings.useDeep ? settings.deepModel : settings.model). The key is stored in the Keychain on this device. A production build keeps it on a server instead.")
                }
                Section {
                    LabeledContent("Location", value: "Files > Lindy")
                    Text("Every page is a Markdown file with front matter and wikilinks. Open the Lindy folder in Files, or point Obsidian at it.")
                        .lindyText(.meta).foregroundStyle(.secondary)
                    Button("Rewrite all files now") {
                        for nb in (try? context.fetch(FetchDescriptor<Notebook>())) ?? [] { VaultWriter.sync(nb) }
                    }
                } header: { Text("Notebook folder") }
                Section("About") {
                    NavigationLink("Acknowledgements") {
                        ScrollView {
                            Text("Young Serif by Bastien Sozeau, SIL Open Font License 1.1.\n\n" + ((Bundle.main.url(forResource: "OFL", withExtension: "txt")).flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""))
                                .lindyText(.meta).padding(Layout.sideMargin)
                        }
                    }
                }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}

struct NewNotebookSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Environment(LessonController.self) private var lesson
    @State private var title = ""
    @State private var icon = "book.closed"
    @State private var accent: AccentToken = .indigo
    @State private var question = ""
    private let icons = ["book.closed", "atom", "globe.europe.africa", "leaf", "brain.head.profile", "music.note", "paintpalette", "building.columns", "cpu", "flame", "sparkles", "heart"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") { TextField("Notebook name", text: $title) }
                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: Spacing.sm) {
                        ForEach(icons, id: \.self) { i in
                            Button { icon = i } label: {
                                Image(systemName: i).frame(width: Layout.minTarget, height: Layout.minTarget)
                                    .background(icon == i ? accent.color.opacity(0.2) : .clear, in: .circle)
                            }.buttonStyle(.plain)
                        }
                    }
                }
                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: Spacing.sm) {
                        ForEach(AccentToken.allCases, id: \.self) { a in
                            Button { accent = a } label: {
                                Circle().fill(a.color).frame(width: 30, height: 30)
                                    .overlay { if a == accent { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) } }
                                    .frame(width: Layout.minTarget, height: Layout.minTarget)
                            }.buttonStyle(.plain)
                        }
                    }
                }
                Section("Starting question (optional)") { TextField("What are you curious about?", text: $question) }
            }
            .navigationTitle("New notebook").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Create") {
                        let nb = Store.newNotebook(title: title, icon: icon, accent: accent, in: context)
                        app.activeNotebookID = nb.id
                        dismiss()
                        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !q.isEmpty { lesson.startTopic(q, app: app, context: context) }
                    }
                }
            }
        }
        .presentationDetents([.large])
    }
}
