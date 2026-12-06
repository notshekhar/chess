import SwiftUI

/// The move list: the mainline in numbered pairs, each variation set out
/// beneath the move it replaces. Click any move to go there.
struct MovesCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Group {
            if state.tree.mainline.isEmpty {
                Text("Play moves on the board to build your line.")
                    .font(Theme.ui(12)).foregroundStyle(Theme.dim)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(4)
            } else {
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .card(padding: 10)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(rows) { row in
                        switch row.kind {
                        case .pair(let number, let white, let black): PairRow(number: number, white: white, black: black)
                        case .variation(let start): VariationRow(start: start)
                        }
                    }
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.never)
            // No anchor: scroll only when the move is out of view, and only as far as needed.
            .onChange(of: state.current) { _, id in
                proxy.scrollTo(rowID(containing: id))
            }
            // Opened partway through a game: start at the move on the board.
            .onAppear { proxy.scrollTo(rowID(containing: state.current), anchor: .center) }
        }
    }

    private var rows: [MoveRow] { MoveRow.build(state.tree) }

    private func rowID(containing id: Int) -> String {
        rows.first { $0.contains(id, in: state.tree) }?.id ?? ""
    }
}

/// A line of the move list.
struct MoveRow: Identifiable {
    enum Kind {
        case pair(number: Int, white: Int?, black: Int?)
        case variation(start: Int)
    }
    let kind: Kind

    var id: String {
        switch kind {
        case .pair(let n, let w, let b): "p\(n)-\(w ?? -1)-\(b ?? -1)"
        case .variation(let s): "v\(s)"
        }
    }

    func contains(_ node: Int, in tree: GameTree) -> Bool {
        switch kind {
        case .pair(_, let w, let b): return node == w || node == b
        case .variation(let s): return tree.path(to: node).contains(s)
        }
    }

    /// Mainline moves pair up by number; a move with alternatives ends its
    /// row, and each alternative gets a row of its own.
    static func build(_ tree: GameTree) -> [MoveRow] {
        var rows: [MoveRow] = []
        var pending: (number: Int, white: Int)?
        func flush() {
            if let p = pending { rows.append(MoveRow(kind: .pair(number: p.number, white: p.white, black: nil))) }
            pending = nil
        }
        for id in tree.mainline {
            let number = tree.moveNumber(id)
            if tree.isWhiteMove(id) {
                flush()
                pending = (number, id)
            } else {
                rows.append(MoveRow(kind: .pair(number: number, white: pending?.white, black: id)))
                pending = nil
            }
            let siblings = tree[tree[id].parent ?? GameTree.root].children.dropFirst()
            if !siblings.isEmpty {
                flush()
                rows += siblings.map { MoveRow(kind: .variation(start: $0)) }
            }
        }
        flush()
        // Past the game's own end, everything tried is a variation.
        if let end = tree.gameEnd { rows += tree[end].children.map { MoveRow(kind: .variation(start: $0)) } }
        return rows
    }
}

private struct PairRow: View {
    @Environment(AppState.self) private var state
    let number: Int
    let white: Int?
    let black: Int?

    var body: some View {
        HStack(spacing: 4) {
            Text("\(number).").font(Theme.ui(11.5).monospacedDigit()).foregroundStyle(Theme.faint).frame(width: 30, alignment: .leading)
            MoveCell(id: white, placeholder: "…").frame(maxWidth: .infinity, alignment: .leading)
            MoveCell(id: black, placeholder: "").frame(maxWidth: .infinity, alignment: .leading)
            let longest = state.longestMove
            if longest > 0 {
                MoveTimes(white: white.flatMap(state.timeSpent), black: black.flatMap(state.timeSpent), longest: longest)
            }
        }
        .id(MoveRow(kind: .pair(number: number, white: white, black: black)).id)
    }
}

/// How long each move of the pair took, chess.com style: the time beside a
/// bar scaled to the game's longest move, White's light above Black's dark.
private struct MoveTimes: View {
    let white: Double?
    let black: Double?
    let longest: Double
    private static let barWidth: CGFloat = 34

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            line(white, fill: Color(hex: 0xbdbdbd))
            line(black, fill: Color(hex: 0x5a5a5a))
        }
        .frame(width: 78, alignment: .trailing)
    }

    @ViewBuilder private func line(_ seconds: Double?, fill: Color) -> some View {
        if let seconds {
            HStack(spacing: 5) {
                Text(formatMoveTime(seconds)).font(Theme.ui(9.5, .medium).monospacedDigit()).foregroundStyle(Theme.dim)
                Capsule().fill(fill)
                    .frame(width: max(2, Self.barWidth * seconds / longest), height: 5)
                    .frame(width: Self.barWidth, alignment: .trailing)
            }
            .frame(height: 10)
        } else {
            Color.clear.frame(height: 10)
        }
    }
}

/// A variation as flowing text, its own sub-variations in brackets.
private struct VariationRow: View {
    @Environment(AppState.self) private var state
    let start: Int

    var body: some View {
        FlowLayout(spacing: 2, lineSpacing: 2) {
            ForEach(tokens(from: start, depth: 0), id: \.key) { token in
                switch token.kind {
                case .number(let text): Text(text).font(Theme.ui(11)).foregroundStyle(Theme.faint).padding(.leading, 3)
                case .move(let id): MoveCell(id: id, placeholder: "", compact: true)
                case .open: Text("(").font(Theme.ui(11.5)).foregroundStyle(Theme.faint)
                case .close: Text(")").font(Theme.ui(11.5)).foregroundStyle(Theme.faint)
                }
            }
        }
        .padding(.leading, 30).padding(.vertical, 3)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.line).frame(width: 2).padding(.leading, 14).padding(.vertical, 4) }
        .id(MoveRow(kind: .variation(start: start)).id)
    }

    private struct Token {
        enum Kind { case number(String), move(Int), open, close }
        let key: String
        let kind: Kind
    }

    /// Variations nested past this depth stay reachable from the board but aren't listed.
    private static let maxDepth = 4

    private func tokens(from start: Int, depth: Int) -> [Token] {
        let tree = state.tree
        var out: [Token] = []
        // A row being removed can still be drawn once after the tree changes:
        // stop at any node the current tree doesn't have.
        var id: Int? = start
        var first = true
        while let node = id, tree.nodes[node] != nil {
            let white = tree.isWhiteMove(node)
            if white || first {
                out.append(Token(key: "n\(node)", kind: .number("\(tree.moveNumber(node))\(white ? "." : "…")")))
            }
            out.append(Token(key: "m\(node)", kind: .move(node)))
            if !first, depth < Self.maxDepth {
                for sibling in tree[tree[node].parent!].children.dropFirst() {
                    out.append(Token(key: "o\(sibling)", kind: .open))
                    out += tokens(from: sibling, depth: depth + 1)
                    out.append(Token(key: "c\(sibling)", kind: .close))
                }
            }
            first = false
            id = tree[node].children.first
        }
        return out
    }
}

/// One clickable move, highlighted when it's the one on the board, with its
/// review badge when the move was notable.
private struct MoveCell: View {
    @Environment(AppState.self) private var state
    let id: Int?
    let placeholder: String
    var compact = false
    @State private var hovering = false

    var body: some View {
        // Optional lookup: a row on its way out may outlive its node by a frame.
        if let id, let ply = state.tree.nodes[id]?.ply {
            let isCurrent = state.current == id
            HStack(spacing: 4) {
                Text(ply.san)
                    .font(Theme.ui(compact ? 11.5 : 12.5, isCurrent ? .semibold : .regular))
                    .foregroundStyle(isCurrent ? Theme.text : compact ? Theme.dim : Color(hex: 0xd6d6d6))
                if let v = state.verdict(for: id), MoveClassStyle.isNotable(v.class) {
                    ClassBadge(moveClass: v.class, size: 13)
                }
            }
            .padding(.horizontal, 6).frame(height: compact ? 20 : 24)
            .background(RoundedRectangle(cornerRadius: 6).fill(isCurrent ? Theme.line : hovering ? Theme.raised : .clear))
            .contentShape(Rectangle())
            .onTapGesture { state.go(to: id) }
            .onHover { hovering = $0 }
            .pointerCursor()
        } else {
            Text(placeholder).font(Theme.ui(12.5)).foregroundStyle(Theme.faint).padding(.horizontal, 6)
        }
    }
}

/// Lays children out left to right, wrapping onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let frames = arrange(subviews, width: width)
        let height = frames.map(\.maxY).max() ?? 0
        return CGSize(width: proposal.width ?? (frames.map(\.maxX).max() ?? 0), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (frame, view) in zip(arrange(subviews, width: bounds.width), subviews) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        return frames
    }
}
