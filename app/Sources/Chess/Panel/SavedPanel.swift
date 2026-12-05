import SwiftUI

/// The import sheet's Saved tab: games saved with ⌘S, newest first. Click
/// to open one exactly as it was saved; the bin deletes it.
struct SavedPanel: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Group {
            if state.savedGames.isEmpty {
                Text("Nothing saved yet. Press Save (⌘S) on any game, your own analysis or an imported one, to keep it here.")
                    .font(Theme.ui(12)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).padding(20)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(state.savedGames) { row in SavedRow(row: row) }
                    }
                    .padding(6)
                }
                .scrollIndicators(.never)
            }
        }
        .frame(height: 344)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.well))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .onAppear { state.refreshSaved() }
    }
}

private struct SavedRow: View {
    @Environment(AppState.self) private var state
    let row: SavedGameRow
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Text(row.result == "*" ? "–" : row.result)
                .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.text)
                .frame(width: 46, height: 22)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.raised))
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).font(Theme.ui(12.5, .medium)).foregroundStyle(Theme.text).lineLimit(1)
                Text("\(row.moves) plies").font(Theme.ui(11)).foregroundStyle(Theme.faint)
            }
            Spacer()
            if state.savedID == row.id {
                Text("OPEN").font(Theme.caps(9)).tracking(0.8).foregroundStyle(Theme.accentSoft)
            }
            Text(row.createdAt, format: .relative(presentation: .named)).font(Theme.ui(11)).foregroundStyle(Theme.dim)
            Button { state.deleteSaved(row) } label: { Image(systemName: "trash") }
                .buttonStyle(IconButtonStyle())
                .opacity(hovering ? 1 : 0)
                .help("Delete this saved game")
        }
        .padding(.horizontal, 10).frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 8).fill(hovering ? Theme.raised : .clear))
        .contentShape(Rectangle())
        .onTapGesture { state.openSaved(row) }
        .onHover { hovering = $0 }
        .pointerCursor()
    }
}
