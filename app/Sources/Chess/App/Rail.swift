import SwiftUI

/// The places the app has, one per rail button; Appearance sits at the rail's foot.
enum Destination {
    case analyse, play, puzzles, appearance

    /// The places at the top of the rail.
    static let places: [Destination] = [.analyse, .play, .puzzles]

    var title: String {
        switch self {
        case .analyse: "Analyse"
        case .play: "Play a bot"
        case .puzzles: "Puzzles"
        case .appearance: "Appearance"
        }
    }

    var symbol: String {
        switch self {
        case .analyse: "checkerboard.rectangle"
        case .play: "cpu"
        case .puzzles: "puzzlepiece"
        case .appearance: "paintpalette"
        }
    }

    var keys: String {
        switch self {
        case .analyse: "⌘1"
        case .play: "⌘2"
        case .puzzles: "⌘3"
        case .appearance: "⌘,"
        }
    }
}

extension AppState {
    /// Where the window is: what the column beside the board shows.
    var destination: Destination {
        if showAppearance { return .appearance }
        if showPuzzles { return .puzzles }
        if showBotPicker || match != nil { return .play }
        return .analyse
    }

    func open(_ place: Destination) {
        switch place {
        case .analyse:
            closeAppearance()
            closeBotPicker()
            if showPuzzles { closePuzzles() }
        case .play:
            if match == nil || showPuzzles || showAppearance { openBotPicker() } else { closeBotPicker() }
        case .puzzles:
            openPuzzles()
        case .appearance:
            if showAppearance { closeAppearance() } else { openAppearance() }
        }
    }
}

/// The window's icon rail, as in loop's desktop app: the places you go down
/// the left edge, settings at the foot. The games list sits beside it.
struct Rail: View {
    @Environment(AppState.self) private var state
    static let width: CGFloat = 60

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Destination.places, id: \.self) { place in
                RailButton(symbol: place.symbol, help: "\(place.title) (\(place.keys))", active: state.destination == place) {
                    state.open(place)
                }
            }
            Spacer()
            AppearanceButton()
        }
        .padding(.top, 10)
        .padding(.bottom, 14)
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background(Theme.page, ignoresSafeAreaEdges: [])
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.hairline).frame(width: 1) }
    }
}

/// One rail icon: lit when it's where you are.
struct RailButton: View {
    let symbol: String
    let help: String
    var active = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(active ? Theme.text : hovering ? Theme.text : Theme.dim)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(active ? Theme.raised : hovering ? Theme.card : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .pointerCursor()
    }
}

/// Appearance at the foot of the rail: board, pieces, sounds and the general switches.
private struct AppearanceButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let place = Destination.appearance
        RailButton(symbol: place.symbol, help: "\(place.title) (\(place.keys))", active: state.destination == place) {
            state.open(place)
        }
    }
}
