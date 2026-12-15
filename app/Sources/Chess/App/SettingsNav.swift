import SwiftUI

/// The settings, in sections; Settings shows one at a time.
enum SettingsSection: String, CaseIterable {
    case appearance, engine, engines, general, updates

    var title: String {
        switch self {
        case .appearance: "Appearance"
        case .engine: "Engine"
        case .engines: "Engines"
        case .general: "General"
        case .updates: "Updates"
        }
    }

    var symbol: String {
        switch self {
        case .appearance: "paintpalette"
        case .engine: "cpu"
        case .engines: "square.stack.3d.up"
        case .general: "gearshape"
        case .updates: "arrow.down.circle"
        }
    }

    var detail: String {
        switch self {
        case .appearance: "Board, pieces, sounds"
        case .engine: "Engines and depths, lines, review"
        case .engines: "Stockfish versions to download"
        case .general: "Sounds on or off"
        case .updates: "New versions from GitHub"
        }
    }
}

/// The panel on Settings: its sections, the one shown marked.
struct SettingsNav: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 2) {
            ForEach(SettingsSection.allCases, id: \.self) { section in
                SectionRow(section: section, chosen: state.settingsSection == section) {
                    state.editingBoard = nil
                    state.settingsSection = section
                }
            }
        }
        .padding(.horizontal, 8)
    }
}

private struct SectionRow: View {
    let section: SettingsSection
    let chosen: Bool
    let pick: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 10) {
                Image(systemName: section.symbol).font(.system(size: 12.5, weight: .medium)).frame(width: 18)
                    .foregroundStyle(chosen ? Theme.accentSoft : Theme.dim)
                VStack(alignment: .leading, spacing: 1) {
                    Text(section.title).font(Theme.ui(13, chosen ? .semibold : .regular)).foregroundStyle(Theme.text)
                    Text(section.detail).font(Theme.ui(11)).foregroundStyle(Theme.faint)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(chosen ? Theme.raised : hovering ? Theme.card : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .pointerCursor()
    }
}
