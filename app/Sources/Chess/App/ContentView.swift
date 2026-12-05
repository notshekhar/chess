import SwiftUI
import UniformTypeIdentifiers

/// The one window, laid out like loop's desktop app: the top strip across,
/// then the rail, the games panel, and the board column (players, board,
/// eval bar) beside the cards column, sized so the board is as big as the
/// height allows.
struct ContentView: View {
    @Environment(AppState.self) private var state

    static let cardsWidth: CGFloat = 340
    private static let gap: CGFloat = 24
    private static let playerBars: CGFloat = 2 * (36 + 10)

    var body: some View {
        VStack(spacing: 0) {
            TopBar()
            HStack(spacing: 0) {
                Rail()
                if state.showSidebar {
                    Sidebar().transition(.move(edge: .leading).combined(with: .opacity))
                }
                GeometryReader { proxy in
                    let board = boardSize(in: proxy.size)
                    HStack(alignment: .top, spacing: Self.gap) {
                        boardColumn(board)
                        cardsColumn.frame(width: Self.cardsWidth, height: board + Self.playerBars)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(Theme.page, ignoresSafeAreaEdges: [])
        .ignoresSafeArea()
        .overlay { importOverlay }
        .overlay { saveOverlay }
        .overlay(alignment: .bottom) { noticeToast }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in dropFile(providers) }
        .animation(Theme.snap, value: state.showImport)
        .animation(Theme.snap, value: state.showBotPicker)
        .animation(Theme.snap, value: state.showPuzzles)
        .animation(Theme.snap, value: state.showAppearance)
        .animation(Theme.snap, value: state.savePrompt == nil)
        .animation(Theme.snap, value: state.notice)
        .preferredColorScheme(.dark)
    }

    private func boardSize(in size: CGSize) -> CGFloat {
        let byHeight = size.height - Self.playerBars - 40
        let byWidth = size.width - Self.cardsWidth - Self.gap - EvalBar.width - 10 - 60
        return max(320, floor(min(byHeight, byWidth) / 8) * 8)
    }

    private func boardColumn(_ board: CGFloat) -> some View {
        VStack(spacing: 10) {
            PlayerBar(white: state.flipped)
            HStack(spacing: 10) {
                BoardView(size: board)
                    .overlay { PuzzleSolvedCard() }
                    .overlay {
                        if let start = state.confetti { Confetti(start: start) }
                    }
                    .overlay { GameOverCard() }
                EvalBar(height: board)
            }
            PlayerBar(white: !state.flipped)
        }
        .frame(width: board + 10 + EvalBar.width)
    }

    @ViewBuilder private var cardsColumn: some View {
        if state.showAppearance {
            AppearancePanel().transition(.opacity)
        } else if state.showBotPicker {
            BotPicker().transition(.opacity)
        } else if state.showPuzzles {
            PuzzlePanel().transition(.opacity)
        } else {
            analysisCards
        }
    }

    private var analysisCards: some View {
        VStack(spacing: 10) {
            if let match = state.match { MatchCard(match: match) }
            EngineCard()
            if !state.tree.mainline.isEmpty, state.headline != nil || !state.review.nodes.isEmpty {
                ReviewCard()
                IdeaCard()
            }
            MovesCard()
            NavBar()
        }
        .padding(.vertical, 0)
    }

    @ViewBuilder private var importOverlay: some View {
        if state.showImport {
            ZStack {
                Color.black.opacity(0.45).ignoresSafeArea()
                    .onTapGesture { withAnimation(Theme.snap) { state.showImport = false } }
                ImportSheet().transition(.opacity.combined(with: .scale(scale: 0.97)))
            }
        }
    }

    @ViewBuilder private var saveOverlay: some View {
        if state.savePrompt != nil {
            ZStack {
                Color.black.opacity(0.45).ignoresSafeArea()
                    .onTapGesture { state.savePrompt = nil }
                SaveSheet().transition(.opacity.combined(with: .scale(scale: 0.97)))
            }
        }
    }

    @ViewBuilder private var noticeToast: some View {
        if let notice = state.notice, !state.showImport {
            Text(notice)
                .font(Theme.ui(12, .medium)).foregroundStyle(Theme.text)
                .padding(.horizontal, 14).frame(height: 34)
                .background(Capsule().fill(Theme.raised))
                .overlay(Capsule().stroke(Theme.line))
                .padding(.bottom, 18)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .onTapGesture { state.notice = nil }
                .task(id: notice) {
                    try? await Task.sleep(for: .seconds(4))
                    if state.notice == notice { state.notice = nil }
                }
        }
    }

    private func dropFile(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            Task { @MainActor in state.open(url) }
        }
        return true
    }
}
