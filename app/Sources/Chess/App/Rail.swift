import SwiftUI

/// The window's icon rail, as in loop's desktop app: the places you go down
/// the left edge, settings at the foot. The games list sits beside it.
struct Rail: View {
    @Environment(AppState.self) private var state
    static let width: CGFloat = 60

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Page.places, id: \.self) { place in
                RailButton(symbol: place.symbol, help: "\(place.title) (\(place.keys))", active: state.page == place) {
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
        let place = Page.appearance
        RailButton(symbol: place.symbol, help: "\(place.title) (\(place.keys))", active: state.page == place) {
            state.open(place)
        }
    }
}
