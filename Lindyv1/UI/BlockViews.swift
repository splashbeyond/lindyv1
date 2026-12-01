import SwiftUI

struct BlockView: View {
    let block: Block
    let accent: Color
    let onGoDeeper: (String) -> Void

    var body: some View {
        let p = block.payload
        switch block.kind {
        case .heading:
            Text(p.text)
                .lindyText(p.level == 3 ? .h3 : .h2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, p.level == 3 ? Spacing.xl : Spacing.xxl)
                .padding(.bottom, p.level == 3 ? Spacing.xs : Spacing.sm)
                .accessibilityAddTraits(.isHeader)
        case .paragraph:
            RichText(raw: p.text, style: .body, accent: accent)
        case .callout:
            CalloutBlock(payload: p, accent: accent).padding(.vertical, Spacing.lg - Spacing.md)
        case .keyTerms:
            KeyTermsBlock(items: p.items, accent: accent).padding(.vertical, Spacing.lg - Spacing.md)
        case .timeline:
            TimelineBlock(items: p.items, accent: accent).padding(.vertical, Spacing.lg - Spacing.md)
        case .diagram:
            DiagramBlock(source: p.text, accent: accent).padding(.vertical, Spacing.lg - Spacing.md)
        case .comparison:
            ComparisonBlock(columns: p.columns, rows: p.rows, accent: accent).padding(.vertical, Spacing.lg - Spacing.md)
        case .quote:
            HStack(alignment: .top, spacing: Spacing.md) {
                RoundedRectangle(cornerRadius: Radius.sm).fill(accent).frame(width: Spacing.xxs)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(p.text).lindyText(.quote)
                    if !p.attribution.isEmpty { Text(p.attribution).lindyText(.meta).foregroundStyle(.secondary) }
                }
            }
            .padding(.vertical, Spacing.sm)
        case .math:
            Text(p.text)
                .font(.system(.body, design: .monospaced)).italic()
                .frame(maxWidth: .infinity)
                .lindyCard(accent)
        case .code:
            ScrollView(.horizontal, showsIndicators: false) {
                Text(p.text).lindyText(.code).padding(Spacing.md)
            }
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Radius.sm))
        case .imagePrompt:
            HStack(spacing: Spacing.sm) {
                Image(systemName: "photo").font(.title2).foregroundStyle(accent)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(p.text.isEmpty ? p.title : p.text).lindyText(.bodySmall)
                    if let url = URL(string: "https://www.google.com/search?tbm=isch&q=" + (p.title.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")) {
                        Link("Search images", destination: url).lindyText(.ui)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lindyCard(accent)
        case .rabbitHoles:
            RabbitHolesBlock(items: p.items, accent: accent, onGoDeeper: onGoDeeper)
        }
    }
}

// MARK: - Callout

struct CalloutBlock: View {
    let payload: BlockPayload
    let accent: Color
    private var symbol: String {
        switch payload.style {
        case "did_you_know": "sparkles"
        case "analogy": "arrow.left.arrow.right"
        case "warning": "exclamationmark.triangle"
        default: "lightbulb"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: symbol).foregroundStyle(accent)
                Text(payload.title.isEmpty ? "Insight" : payload.title).lindyText(.h3)
            }
            RichText(raw: payload.text, style: .bodySmall, accent: accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lindyCard(accent)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Key terms

struct KeyTermsBlock: View {
    let items: [BlockPayload.Item]
    let accent: Color
    @State private var open: Set<String> = []
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Key terms").lindyText(.overline).foregroundStyle(.secondary)
            ForEach(items, id: \.a) { item in
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Button {
                        withAnimation(.spring(duration: 0.3)) {
                            if open.contains(item.a) { open.remove(item.a) } else { open.insert(item.a) }
                        }
                    } label: {
                        HStack {
                            Text(item.a).lindyText(.ui).foregroundStyle(accent)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .rotationEffect(.degrees(open.contains(item.a) ? 90 : 0))
                                .foregroundStyle(.secondary)
                        }
                        .frame(minHeight: Layout.minTarget - Spacing.xs)
                    }
                    .buttonStyle(.plain)
                    if open.contains(item.a) {
                        Text(item.b).lindyText(.bodySmall).transition(.blurReplace)
                    }
                }
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.xxs)
                .background(accent.opacity(0.08), in: .rect(cornerRadius: Radius.md, style: .continuous))
            }
        }
    }
}

// MARK: - Timeline

struct TimelineBlock: View {
    let items: [BlockPayload.Item]
    let accent: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                HStack(alignment: .top, spacing: Spacing.md) {
                    VStack(spacing: 0) {
                        Circle().fill(accent).frame(width: Spacing.sm, height: Spacing.sm).padding(.top, Spacing.xs)
                        if i < items.count - 1 {
                            Rectangle().fill(accent.opacity(0.25)).frame(width: 2).frame(maxHeight: .infinity)
                        }
                    }
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(item.a).lindyText(.overline).foregroundStyle(accent)
                        Text(item.b).lindyText(.h3)
                        if !item.c.isEmpty { Text(item.c).lindyText(.bodySmall) }
                    }
                    .padding(.bottom, Spacing.lg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

// MARK: - Comparison

struct ComparisonBlock: View {
    let columns: [String]
    let rows: [[String]]
    let accent: Color
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: Spacing.lg, verticalSpacing: Spacing.sm) {
                GridRow {
                    ForEach(columns, id: \.self) { Text($0).lindyText(.overline).foregroundStyle(accent) }
                }
                Divider().gridCellUnsizedAxes(.horizontal)
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { i, cell in
                            Text(cell).lindyText(i == 0 ? .ui : .bodySmall).frame(minWidth: 72, alignment: .leading)
                        }
                    }
                }
            }
            .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.md)
        }
        .background(accent.opacity(0.06), in: .rect(cornerRadius: Radius.lg, style: .continuous))
    }
}

// MARK: - Diagram (simple flowchart renderer; other mermaid shows as code)

struct DiagramBlock: View {
    let source: String
    let accent: Color

    private struct Graph { var order: [String] = []; var labels: [String: String] = [:]; var edges: [(String, String)] = [] }

    private var graph: Graph? {
        let text = source.replacingOccurrences(of: "\n", with: ";")
        let statements = text.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        guard statements.first?.lowercased().hasPrefix("graph") == true || statements.first?.lowercased().hasPrefix("flowchart") == true else { return nil }
        var g = Graph()
        func node(_ raw: String) -> String {
            let t = raw.trimmingCharacters(in: .whitespaces)
            var id = t, label = t
            if let o = t.firstIndex(where: { "[({".contains($0) }), let c = t.lastIndex(where: { "])}".contains($0) }), o < c {
                id = String(t[..<o]).trimmingCharacters(in: .whitespaces)
                label = String(t[t.index(after: o)..<c]).trimmingCharacters(in: CharacterSet(charactersIn: "\"[](){} "))
            }
            if g.labels[id] == nil { g.order.append(id) }
            if label != id || g.labels[id] == nil { g.labels[id] = label }
            return id
        }
        for s in statements.dropFirst() where s.contains("-->") {
            let parts = s.components(separatedBy: "-->").map { $0.replacingOccurrences(of: #"\|[^|]*\|"#, with: "", options: .regularExpression) }
            for i in 0..<(parts.count - 1) { g.edges.append((node(parts[i]), node(parts[i + 1]))) }
        }
        return g.edges.isEmpty ? nil : g
    }

    var body: some View {
        if let g = graph {
            // Level = longest path from a root.
            let levels: [[String]] = {
                var level: [String: Int] = [:]
                for id in g.order { level[id] = 0 }
                for _ in 0..<g.order.count { for (a, b) in g.edges { level[b] = max(level[b] ?? 0, (level[a] ?? 0) + 1) } }
                let maxL = level.values.max() ?? 0
                return (0...maxL).map { l in g.order.filter { level[$0] == l } }
            }()
            VStack(spacing: Spacing.xs) {
                ForEach(Array(levels.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: Spacing.sm) {
                        ForEach(row, id: \.self) { id in
                            Text(g.labels[id] ?? id).lindyText(.ui)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
                                .background(accent.opacity(0.12), in: .rect(cornerRadius: Radius.md, style: .continuous))
                        }
                    }
                    if i < levels.count - 1 { Image(systemName: "arrow.down").foregroundStyle(accent.opacity(0.7)) }
                }
            }
            .frame(maxWidth: .infinity)
            .lindyCard(accent)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                Text(source).lindyText(.code).padding(Spacing.md)
            }
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Radius.sm))
        }
    }
}

// MARK: - Rabbit holes

struct RabbitHolesBlock: View {
    let items: [BlockPayload.Item]
    let accent: Color
    let onGoDeeper: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Divider().padding(.top, Spacing.lg)
            Text("Rabbit holes").lindyText(.overline).foregroundStyle(.secondary).padding(.top, Spacing.xs)
            ForEach(items, id: \.a) { item in
                Button { onGoDeeper(item.a) } label: {
                    HStack(spacing: Spacing.sm) {
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            Text(item.a).lindyText(.h3)
                            Text(item.b).lindyText(.bodySmall).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: Spacing.sm)
                        Image(systemName: "arrow.down.right").foregroundStyle(accent)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lindyCard(accent)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens a subtopic page")
            }
        }
    }
}

// MARK: - Skeleton

struct SkeletonBlocks: View {
    @State private var phase = false
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            ForEach(0..<5, id: \.self) { i in
                RoundedRectangle(cornerRadius: Radius.sm)
                    .fill(.quaternary)
                    .frame(height: i % 3 == 0 ? Spacing.lg : Spacing.md)
                    .frame(maxWidth: i % 3 == 2 ? 220 : .infinity)
            }
        }
        .opacity(phase ? 0.4 : 0.9)
        .onAppear { withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { phase = true } }
        .accessibilityLabel("Writing")
    }
}
