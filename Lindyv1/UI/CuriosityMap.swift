import SwiftUI
import SwiftData

/// Force-directed graph of every page. Canvas + TimelineView physics (PRD 3.4).
@MainActor final class GraphModel {
    struct Node { var id: UUID; var title: String; var pos: CGPoint; var vel: CGVector = .zero; var radius: CGFloat; var color: Color; var isNew: Bool }
    struct Edge { var a: Int; var b: Int; var dashed: Bool }
    var nodes: [Node] = []
    var edges: [Edge] = []
    var energy: CGFloat = 1
    private var signature = ""

    func rebuild(pages: [Page], lastVisit: Date) {
        let sig = pages.map { $0.id.uuidString + "\($0.blocks.count)" }.joined()
        guard sig != signature else { return }
        signature = sig
        var index: [UUID: Int] = [:]
        var old: [UUID: Node] = [:]
        for n in nodes { old[n.id] = n }
        nodes = pages.enumerated().map { i, p in
            index[p.id] = i
            let length = p.blocks.reduce(0) { $0 + $1.payload.text.count }
            let r = 7 + min(15, sqrt(CGFloat(length)) / 3.5)
            var pos = old[p.id]?.pos
            if pos == nil {
                if let parent = p.parent, let pn = old[parent.id]?.pos { pos = CGPoint(x: pn.x + .random(in: -30...30), y: pn.y + .random(in: -30...30)) }
                else { pos = CGPoint(x: .random(in: -160...160), y: .random(in: -160...160)) }
            }
            return Node(id: p.id, title: p.title, pos: pos!, radius: r, color: (p.notebook?.accent ?? .indigo).color, isNew: p.createdAt > lastVisit)
        }
        edges = []
        let byTitle = Dictionary(pages.map { ($0.title.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        for p in pages {
            guard let a = index[p.id] else { continue }
            if let parent = p.parent, let b = index[parent.id] { edges.append(Edge(a: b, b: a, dashed: false)) }
            for hole in p.blocks.filter({ $0.kind == .rabbitHoles }).flatMap(\.payload.items) {
                if let target = byTitle[hole.a.lowercased()], target.id != p.id, target.parent?.id != p.id, let b = index[target.id] {
                    edges.append(Edge(a: a, b: b, dashed: true))
                }
            }
        }
        energy = 1
    }

    func step() {
        guard energy > 0.02, nodes.count > 0 else { return }
        let n = nodes.count
        var force = [CGVector](repeating: .zero, count: n)
        for i in 0..<n {
            for j in (i + 1)..<max(i + 1, n) {
                var dx = nodes[i].pos.x - nodes[j].pos.x, dy = nodes[i].pos.y - nodes[j].pos.y
                var d2 = dx * dx + dy * dy
                if d2 < 1 { dx = .random(in: -1...1); dy = .random(in: -1...1); d2 = 1 }
                let f = 2600 / d2
                let d = sqrt(d2)
                force[i].dx += dx / d * f; force[i].dy += dy / d * f
                force[j].dx -= dx / d * f; force[j].dy -= dy / d * f
            }
        }
        for e in edges {
            let dx = nodes[e.b].pos.x - nodes[e.a].pos.x, dy = nodes[e.b].pos.y - nodes[e.a].pos.y
            let d = max(1, sqrt(dx * dx + dy * dy))
            let rest: CGFloat = e.dashed ? 140 : 80
            let f = (d - rest) * (e.dashed ? 0.004 : 0.02)
            force[e.a].dx += dx / d * f; force[e.a].dy += dy / d * f
            force[e.b].dx -= dx / d * f; force[e.b].dy -= dy / d * f
        }
        var total: CGFloat = 0
        for i in 0..<n {
            force[i].dx -= nodes[i].pos.x * 0.004; force[i].dy -= nodes[i].pos.y * 0.004
            nodes[i].vel.dx = (nodes[i].vel.dx + force[i].dx) * 0.82
            nodes[i].vel.dy = (nodes[i].vel.dy + force[i].dy) * 0.82
            nodes[i].pos.x += nodes[i].vel.dx; nodes[i].pos.y += nodes[i].vel.dy
            total += abs(nodes[i].vel.dx) + abs(nodes[i].vel.dy)
        }
        energy = total / CGFloat(n)
    }

    func hit(_ p: CGPoint) -> UUID? {
        nodes.last { hypot($0.pos.x - p.x, $0.pos.y - p.y) <= max(22, $0.radius + 8) }?.id
    }
}

struct CuriosityMapView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Query private var allPages: [Page]
    @Query(sort: \Notebook.sortIndex) private var notebooks: [Notebook]
    @State private var model = GraphModel()
    @State private var filter: UUID?
    @State private var zoom: CGFloat = 1
    @State private var baseZoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var basePan: CGSize = .zero
    @State private var selected: UUID?
    @State private var lastVisit = Date(timeIntervalSinceNow: -60)

    private var pages: [Page] { filter == nil ? allPages : allPages.filter { $0.notebook?.id == filter } }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                TimelineView(.animation) { _ in
                    let _ = model.step()
                    let zoom = self.zoom, pan = self.pan, selected = self.selected
                    Canvas { ctx, size in
                        func screen(_ p: CGPoint) -> CGPoint {
                            CGPoint(x: center.x + pan.width + p.x * zoom, y: center.y + pan.height + p.y * zoom)
                        }
                        for e in model.edges {
                            var path = Path(); path.move(to: screen(model.nodes[e.a].pos)); path.addLine(to: screen(model.nodes[e.b].pos))
                            ctx.stroke(path, with: .color(.secondary.opacity(e.dashed ? 0.35 : 0.5)),
                                       style: StrokeStyle(lineWidth: 1.2, dash: e.dashed ? [4, 4] : []))
                        }
                        for n in model.nodes {
                            let c = screen(n.pos), r = n.radius * zoom
                            if n.isNew { ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 1.8, y: c.y - r * 1.8, width: r * 3.6, height: r * 3.6)), with: .color(n.color.opacity(0.18))) }
                            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(n.color))
                            if n.id == selected { ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r - 3, y: c.y - r - 3, width: r * 2 + 6, height: r * 2 + 6)), with: .color(.primary), lineWidth: 2) }
                            if zoom > 0.55 || n.id == selected {
                                ctx.draw(Text(n.title).font(.system(size: 11, weight: .medium)).foregroundStyle(.primary), at: CGPoint(x: c.x, y: c.y + r + 10))
                            }
                        }
                    }
                }
                .contentShape(.rect)
                .gesture(SpatialTapGesture(count: 2).onEnded { v in
                    if let id = model.hit(toWorld(v.location, center)), let p = Store.page(id, in: context) { dismiss(); app.open(p) }
                })
                .gesture(SpatialTapGesture().onEnded { v in
                    selected = model.hit(toWorld(v.location, center))
                })
                .gesture(DragGesture().onChanged { pan = CGSize(width: basePan.width + $0.translation.width, height: basePan.height + $0.translation.height) }
                    .onEnded { _ in basePan = pan })
                .simultaneousGesture(MagnifyGesture().onChanged { zoom = min(4, max(0.25, baseZoom * $0.magnification)) }.onEnded { _ in baseZoom = zoom })
                .overlay(alignment: .bottom) { preview }
                .background(Color.paper)
            }
            .navigationTitle("Curiosity map").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Notebook", selection: $filter) {
                            Text("All notebooks").tag(UUID?.none)
                            ForEach(notebooks) { Text($0.title).tag(UUID?.some($0.id)) }
                        }
                    } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
                }
            }
            .onAppear { model.rebuild(pages: pages, lastVisit: lastVisit) }
            .onChange(of: filter) { _, _ in model.rebuild(pages: pages, lastVisit: lastVisit) }
            .onChange(of: allPages.count) { _, _ in model.rebuild(pages: pages, lastVisit: lastVisit) }
        }
    }

    private func toWorld(_ p: CGPoint, _ center: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - center.x - pan.width) / zoom, y: (p.y - center.y - pan.height) / zoom)
    }

    @ViewBuilder private var preview: some View {
        if let id = selected, let page = allPages.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(page.title).lindyText(.h3)
                if !page.summary.isEmpty { Text(page.summary).lindyText(.bodySmall).foregroundStyle(.secondary).lineLimit(3) }
                Button("Open page") { dismiss(); app.open(page) }.buttonStyle(.glassProminent)
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.xl, style: .continuous))
            .padding(Spacing.md)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
