import SwiftUI

/// The panel beside the rail (⌘B), as in loop's desktop app: "Chess", then
/// what the page shown puts there: its games (GamesPanel), the puzzles
/// you've tried (PuzzlesPanel), or the settings' sections (SettingsNav).
/// Every page has one, so the panel never comes and goes as you change page.
struct Sidebar: View {
    @Environment(AppState.self) private var state
    static let width: CGFloat = 256

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Chess").font(Theme.ui(17, .semibold)).foregroundStyle(Theme.text)
                .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 12)
            content.id(state.page)
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.sidebar, ignoresSafeAreaEdges: [])
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.hairline).frame(width: 1) }
        // It changes with the page in place: no slide, no fade.
        .transaction { $0.animation = nil }
    }

    @ViewBuilder private var content: some View {
        if let games = state.page.games {
            GamesPanel(scope: games)
        } else if state.page == .puzzles {
            PuzzlesPanel()
        } else {
            SettingsNav()
        }
    }
}

/// A panel list's name, icon and count above it.
struct ListTitle: View {
    let symbol: String
    let title: String
    let count: Int

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).frame(width: 16)
            Text(title).font(Theme.ui(12.5, .medium))
            Text("\(count)").font(Theme.ui(11).monospacedDigit()).foregroundStyle(Theme.faint)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 10).frame(height: 30)
    }
}

/// What a panel list says when it's empty or nothing matches.
struct PanelHint: View {
    let text: String

    var body: some View {
        Text(text).font(Theme.ui(11.5)).foregroundStyle(Theme.faint)
            .padding(.horizontal, 18).padding(.top, 4)
    }
}

/// The words typed in a panel's filter, each found in `title`.
func matches(_ title: String, filter: String) -> Bool {
    filter.lowercased().split(separator: " ").allSatisfy { title.lowercased().contains($0) }
}

/// One of the panel's actions: an icon, what it does, and its keys on hover.
struct PanelRow: View {
    let symbol: String
    let title: String
    let keys: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 12.5, weight: .medium)).frame(width: 18)
                    .foregroundStyle(hovering ? Theme.text : Theme.dim)
                Text(title).font(Theme.ui(13)).foregroundStyle(hovering ? Theme.text : Color(hex: 0xd0d0d0))
                Spacer(minLength: 0)
                if hovering { Text(keys).font(Theme.ui(11)).foregroundStyle(Theme.faint) }
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(hovering ? Theme.card : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .pointerCursor()
    }
}

/// A search-style filter box.
struct FilterField: View {
    @Binding var text: String
    var prompt = "Filter games"
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.faint)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(Theme.ui(12.5))
                .focused($focused)
                .onKeyPress(.escape) { text = ""; focused = false; return .handled }
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(Theme.faint) }
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9).frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(focused ? Theme.raised : Theme.card))
    }
}

/// Shows or hides the games panel (⌘B).
struct SidebarToggle: View {
    @Environment(AppState.self) private var state
    var body: some View {
        Button { state.toggleSidebar() } label: { Image(systemName: "sidebar.left") }
            .buttonStyle(IconButtonStyle())
            .help(state.showSidebar ? "Hide the panel (⌘B)" : "Show the panel (⌘B)")
    }
}
