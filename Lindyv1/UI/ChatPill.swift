import SwiftUI
import SwiftData

struct ChatPill: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Environment(LessonController.self) private var lesson
    @Query private var pages: [Page]
    @State private var mode: ChatMode = .ask
    @State private var breathing = false
    @State private var sparkVisible = true
    @FocusState private var focused: Bool
    @Namespace private var glassNS

    private var page: Page? { app.currentPageID.flatMap { id in pages.first { $0.id == id } } }
    private var accent: Color { (page?.notebook?.accent ?? .indigo).color }
    private var canSend: Bool { !app.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        GlassEffectContainer(spacing: Spacing.sm) {
            VStack(alignment: .trailing, spacing: Spacing.sm) {
                if app.pillState != .minimized, sparkVisible, !lesson.sparks.isEmpty, !lesson.isStreaming, !focused {
                    sparksRow
                }
                if app.pillState == .expanded, let page { thread(page) }
                if let label = app.anchorLabel, app.pillState != .minimized { contextChip(label) }
                if app.pillState == .minimized { minimized } else { capsule }
            }
            .padding(.horizontal, Layout.pillInset)
            .padding(.bottom, Layout.pillInset)
        }
        .animation(.spring(duration: 0.4, bounce: 0.2), value: app.pillState)
        .onChange(of: lesson.sparksStamp) { _, _ in
            sparkVisible = true
            Task { @MainActor in
                let stamp = lesson.sparksStamp
                try? await Task.sleep(for: .seconds(AppConfig.sparksFadeSeconds))
                if stamp == lesson.sparksStamp { withAnimation { sparkVisible = false } }
            }
        }
        .onChange(of: app.scrollTick) { _, _ in
            sparkVisible = false
            guard app.pillState == .compact, !focused, !canSend else { return }
            let tick = app.scrollTick
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(AppConfig.pillAutoMinimizeSeconds))
                if tick == app.scrollTick, app.pillState == .compact, !focused, !canSend { app.pillState = .minimized }
            }
        }
        .onChange(of: lesson.isStreaming) { _, on in
            if on { breathing = true } else { breathing = false }
        }
    }

    // MARK: pieces

    private var minimized: some View {
        Button { app.pillState = .compact } label: {
            Image(systemName: "sparkles").font(.title3.weight(.semibold)).foregroundStyle(accent)
                .frame(width: Layout.pillHeight, height: Layout.pillHeight)
        }
        .glassEffect(.regular.interactive(), in: .circle)
        .glassEffectID("pill", in: glassNS)
        .accessibilityLabel("Open Lindy chat")
    }

    private var capsule: some View {
        HStack(spacing: Spacing.xs) {
            Button {
                app.pillState = app.pillState == .expanded ? .compact : .expanded
            } label: {
                Image(systemName: app.pillState == .expanded ? "chevron.down" : "text.bubble")
                    .frame(width: Layout.minTarget, height: Layout.minTarget)
                    .contentTransition(.symbolEffect(.replace))
            }
            .disabled(page == nil)
            TextField(page == nil ? "What are you curious about?" : "Ask, or go deeper...", text: Bindable(app).draft, axis: .vertical)
                .lindyText(.chat)
                .lineLimit(1...3)
                .focused($focused)
                .submitLabel(.send)
                .onSubmit { send() }
            sendButton
        }
        .padding(.leading, Spacing.xs)
        .padding(.trailing, Spacing.xs)
        .frame(minHeight: Layout.pillHeight)
        .glassEffect(.regular.interactive(), in: .capsule)
        .glassEffectID("pill", in: glassNS)
        .overlay(
            Capsule().strokeBorder(accent.opacity(breathing ? 0.55 : 0), lineWidth: 2)
                .animation(breathing ? .easeInOut(duration: 1.6).repeatForever(autoreverses: true) : .default, value: breathing)
        )
    }

    @ViewBuilder private var sendButton: some View {
        if lesson.isStreaming {
            Button { lesson.stop() } label: { sendIcon("stop.fill") }
                .accessibilityLabel("Stop writing")
        } else {
            Menu {
                if page != nil {
                    ForEach(ChatMode.allCases) { m in
                        Button { mode = m; send() } label: { Label(m.rawValue, systemImage: m.symbol) }
                    }
                }
            } label: {
                sendIcon("arrow.up")
            } primaryAction: { send() }
            .disabled(!canSend)
            .accessibilityLabel("Send")
        }
    }

    private func sendIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 36, height: 36)
            .background(canSend || lesson.isStreaming ? accent : Color.secondary.opacity(0.35), in: .circle)
            .frame(width: Layout.minTarget, height: Layout.minTarget)
            .contentTransition(.symbolEffect(.replace))
    }

    private var sparksRow: some View {
        VStack(alignment: .trailing, spacing: Spacing.xs) {
            ForEach(Array(lesson.sparks.enumerated()), id: \.offset) { i, spark in
                Button { app.draft = spark; send() } label: {
                    Text(spark).lindyText(.ui)
                        .padding(.horizontal, Layout.chipPadding)
                        .frame(height: Layout.chipHeight)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
                .transition(.scale(scale: 0.8).combined(with: .opacity).animation(.spring(duration: 0.35, bounce: 0.3).delay(Double(i) * 0.06)))
            }
        }
    }

    private func contextChip(_ label: String) -> some View {
        HStack(spacing: Spacing.xs) {
            Text("About: \(label)").lindyText(.meta)
            Button { app.clearAnchor() } label: { Image(systemName: "xmark.circle.fill") }
                .accessibilityLabel("Clear context")
        }
        .padding(.horizontal, Layout.chipPadding)
        .frame(height: Layout.chipHeight)
        .glassEffect(.regular, in: .capsule)
    }

    private func thread(_ page: Page) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    if page.sortedMessages.isEmpty {
                        Text("This page's conversation will show up here.").lindyText(.meta).foregroundStyle(.secondary)
                    }
                    ForEach(page.sortedMessages) { m in
                        VStack(alignment: m.isUser ? .trailing : .leading, spacing: Spacing.xs) {
                            if !m.text.isEmpty {
                                Text(m.text).lindyText(.chat)
                                    .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
                                    .glassEffect(m.isUser ? .regular.tint(accent.opacity(0.25)) : .clear, in: .rect(cornerRadius: Radius.lg, style: .continuous))
                            }
                            if let target = m.touchedBlockIDs.first, !m.isUser {
                                Button { app.jumpTarget = target } label: {
                                    Label("Jump to section", systemImage: "arrow.down.to.line").lindyText(.meta)
                                        .padding(.horizontal, Layout.chipPadding).frame(height: Layout.chipHeight)
                                        .glassEffect(.regular.interactive(), in: .capsule)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: m.isUser ? .trailing : .leading)
                        .id(m.id)
                    }
                }
                .padding(Spacing.md)
            }
            .frame(maxHeight: 380)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.xl, style: .continuous))
            .onChange(of: page.messages.count) { _, _ in
                if let last = page.sortedMessages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
        }
    }

    // MARK: send

    private func send() {
        let text = app.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        defer { app.draft = ""; focused = false; mode = .ask; app.clearAnchor() }
        guard let page else {
            lesson.startTopic(text, app: app, context: context)
            return
        }
        let anchor = app.anchorBlockID.flatMap { id in page.blocks.first { $0.id == id } }
        switch mode {
        case .ask:
            let intent: LessonIntent = page.blocks.isEmpty ? .createPage : .ask
            lesson.send(intent: intent, text: text, page: page, anchor: anchor, context: context)
        case .deeper:
            lesson.goDeeper(term: text, from: page, app: app, context: context)
        case .simpler, .detailed, .visual:
            lesson.send(intent: .rewrite, text: "\(mode.rawValue). \(text)", page: page, anchor: nil, context: context)
        }
    }
}
