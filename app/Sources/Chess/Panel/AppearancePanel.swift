import SwiftUI

/// Appearance, in place of the cards beside the board (⌘,): the board
/// colours, the pieces and the sounds — built-in first, then yours, each with
/// a "+" to add one — and the general switches.
struct AppearancePanel: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if let board = state.editingBoard {
                BoardEditor(board: board) { state.editingBoard = nil }
                    .id(board.id)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        BoardSection { state.editingBoard = $0 }
                        PieceSection()
                        SoundSection()
                        GeneralSection()
                    }
                    .padding(.bottom, 4)
                }
                .scrollIndicators(.never)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .card(padding: 14)
        .animation(Theme.snap, value: state.editingBoard)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "paintpalette.fill").foregroundStyle(Theme.accentSoft)
            Text(title)
                .font(Theme.ui(15, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
            Spacer()
        }
    }

    private var title: String {
        guard let board = state.editingBoard else { return "Appearance" }
        return board.label.isEmpty ? "New board" : "Edit \(board.label)"
    }
}

/// A section's caps title, with an optional "+" on the right.
private struct SectionTitle: View {
    let title: String
    var add: (help: String, action: () -> Void)?

    var body: some View {
        HStack {
            Text(title).font(Theme.caps(10)).tracking(0.8).foregroundStyle(Theme.faint)
            Spacer()
            if let add {
                Button(action: add.action) { Image(systemName: "plus") }
                    .buttonStyle(IconButtonStyle()).help(add.help)
            }
        }
    }
}

/// A grid tile: the chosen one is ringed, yours show edit and delete on hover.
private struct Tile<Preview: View>: View {
    let label: String
    let chosen: Bool
    var edit: (() -> Void)?
    var delete: (() -> Void)?
    let choose: () -> Void
    @ViewBuilder let preview: () -> Preview
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 5) {
            preview()
                .frame(height: 58).frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(chosen ? Theme.accent : hovering ? Theme.line : .clear, lineWidth: 2).padding(-3))
                .overlay(alignment: .topTrailing) { if hovering { tools } }
            Text(label).font(Theme.ui(10.5, .medium)).foregroundStyle(chosen ? Theme.text : Theme.dim).lineLimit(1)
        }
        .padding(3)
        .contentShape(Rectangle())
        .onTapGesture(perform: choose)
        .onHover { hovering = $0 }
        .pointerCursor()
    }

    private var tools: some View {
        HStack(spacing: 2) {
            if let edit { toolButton("pencil", help: "Edit", action: edit) }
            if let delete { toolButton("trash", help: "Delete", action: delete) }
        }
        .padding(3)
    }

    private func toolButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 20, height: 20).background(Circle().fill(.black.opacity(0.55)))
        }
        .buttonStyle(.plain).help(help)
    }
}

private let tileColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

private struct BoardSection: View {
    @Environment(AppState.self) private var state
    let edit: (BoardTheme) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "BOARD", add: ("Make a board of your own", { edit(BoardEditor.blank(from: state.theme)) }))
            LazyVGrid(columns: tileColumns, spacing: 8) {
                ForEach(state.boardThemes) { board in
                    Tile(label: board.label, chosen: state.theme.id == board.id,
                         edit: board.isCustom ? { edit(board) } : nil,
                         delete: board.isCustom ? { state.deleteBoard(board) } : nil,
                         choose: { state.theme = board }) {
                        BoardSample(theme: board)
                    }
                }
            }
        }
    }
}

private struct PieceSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "PIECES", add: ("Add a folder of pieces", { state.importPieces() }))
            LazyVGrid(columns: tileColumns, spacing: 8) {
                ForEach(state.pieceSets) { set in
                    Tile(label: set.name, chosen: state.pieceSet.id == set.id,
                         delete: set.isCustom ? { state.delete(set) } : nil,
                         choose: { state.pieceSet = set }) {
                        PieceSample(set: set, theme: state.theme)
                    }
                }
            }
            Hint("A folder of twelve images named wK wQ wR wB wN wP bK bQ bR bB bN bP, as .svg or .png.")
        }
    }
}

private struct SoundSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "SOUNDS", add: ("Add a folder of sounds", { state.importSounds() }))
            VStack(spacing: 1) {
                ForEach(state.soundSets) { set in SoundRow(set: set) }
            }
            SoundPreviewRow()
            Hint("Name files move, capture, castle, check, checkmate, promotion, game-start or low-on-time (.wav .mp3 .m4a .aiff .caf); any left out stay the built-in ones. Brilliant and great-move sounds always stay the same.")
        }
    }
}

/// One sound set: picking it plays a move with it.
private struct SoundRow: View {
    @Environment(AppState.self) private var state
    let set: SoundSet
    @State private var hovering = false

    var body: some View {
        let chosen = state.soundSet.id == set.id
        HStack(spacing: 10) {
            Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 13)).foregroundStyle(chosen ? Theme.accent : Theme.faint)
            Text(set.name).font(Theme.ui(12.5, chosen ? .semibold : .regular)).foregroundStyle(chosen ? Theme.text : Color(hex: 0xd0d0d0))
            Spacer()
            if hovering, set.isCustom {
                Button { state.delete(set) } label: { Image(systemName: "trash").font(.system(size: 10.5)) }
                    .buttonStyle(.plain).foregroundStyle(Theme.dim).help("Delete")
            }
        }
        .padding(.horizontal, 10).frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(chosen ? Theme.raised : hovering ? Theme.well : .clear))
        .contentShape(Rectangle())
        .onTapGesture { state.choose(set) }
        .onHover { hovering = $0 }
        .pointerCursor()
    }
}

/// Small play buttons for the sounds a set may replace, to hear the set in use.
private struct SoundPreviewRow: View {
    @Environment(AppState.self) private var state

    var body: some View {
        FlowRow(spacing: 4) {
            ForEach(Sound.replaceable, id: \.self) { sound in
                Button { state.previewSounds(sound) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "play.fill").font(.system(size: 7))
                        Text(sound.title)
                    }
                    .font(Theme.ui(10.5, .medium))
                    .foregroundStyle(Theme.dim)
                    .padding(.horizontal, 7).frame(height: 20)
                    .background(Capsule().fill(Theme.well))
                }
                .buttonStyle(.plain).pointerCursor()
            }
        }
    }
}

private struct GeneralSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "GENERAL")
            row("Sounds", on: state.soundEnabled) { state.toggleSound() }
            row("Engine on the board", on: state.live.enabled) { state.setEngine(!state.live.enabled) }
            row("Eval bar with the engine off", on: state.evalBarOnly) { state.setEvalBarOnly(!state.evalBarOnly) }
        }
    }

    private func row(_ title: String, on: Bool, flip: @escaping () -> Void) -> some View {
        HStack {
            Text(title).font(Theme.ui(12.5)).foregroundStyle(Theme.text)
            Spacer()
            Switch(isOn: Binding(get: { on }, set: { if $0 != on { flip() } }))
        }
    }
}

private struct Hint: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(Theme.ui(10.5)).foregroundStyle(Theme.faint).fixedSize(horizontal: false, vertical: true)
    }
}

/// Lays its children out left to right, wrapping onto new lines.
private struct FlowRow: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews, width: bounds.width)
        for (subview, point) in zip(subviews, rows.points) {
            subview.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            widest = max(widest, x - spacing)
            line = max(line, size.height)
        }
        return (points, widest, y + line)
    }
}
