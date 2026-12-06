import SwiftUI
import UniformTypeIdentifiers

/// The one window, laid out like loop's desktop app: the top strip across,
/// then the rail, the games panel, and the page you're on (Pages/), over
/// which the import and save sheets and the notice toast come and go.
struct ContentView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 0) {
            TopBar()
            HStack(spacing: 0) {
                Rail()
                if state.showSidebar {
                    Sidebar().transition(.move(edge: .leading).combined(with: .opacity))
                }
                CurrentPage()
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
        .animation(Theme.snap, value: state.page)
        .animation(Theme.snap, value: state.savePrompt == nil)
        .animation(Theme.snap, value: state.notice)
        .preferredColorScheme(.dark)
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

/// The page `AppState.page` names: the window's one switch between pages.
private struct CurrentPage: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Group {
            switch state.page {
            case .analyse: AnalysePage()
            case .play: PlayPage()
            case .puzzles: PuzzlesPage()
            case .appearance: AppearancePage()
            }
        }
        .transition(.opacity)
    }
}
