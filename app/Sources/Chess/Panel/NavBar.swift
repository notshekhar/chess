import SwiftUI

/// Under the cards, two pills like the site's: board tools (flip, colours,
/// sound) on the left; start, back, forward and end on the right.
struct NavBar: View {
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 8) {
            Pill {
                Button { state.flip() } label: { Image(systemName: "arrow.up.arrow.down") }
                    .buttonStyle(PillButtonStyle()).help("Flip board (F)")
                ThemeMenu()
                Button { state.toggleSound() } label: { Image(systemName: state.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill") }
                    .buttonStyle(PillButtonStyle()).help(state.soundEnabled ? "Mute sounds (M)" : "Unmute sounds (M)")
            }
            Spacer()
            Pill {
                Button { state.first() } label: { Image(systemName: "backward.end.fill") }
                    .buttonStyle(PillButtonStyle()).disabled(state.current == GameTree.root).help("Start (↑)")
                Button { state.back() } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(PillButtonStyle()).disabled(state.current == GameTree.root).help("Back (←)")
                Button { state.forward() } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(PillButtonStyle()).disabled(state.node.children.isEmpty).help("Forward (→)")
                Button { state.last() } label: { Image(systemName: "forward.end.fill") }
                    .buttonStyle(PillButtonStyle()).disabled(state.node.children.isEmpty).help("End (↓)")
            }
        }
    }
}

/// A capsule holding a row of round buttons.
private struct Pill<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        HStack(spacing: 2) { content }
            .padding(4)
            .background(Capsule().fill(Theme.card))
    }
}

/// A round button inside a pill: clear until hovered.
private struct PillButtonStyle: ButtonStyle {
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(enabled ? (hovering ? Theme.text : Color(hex: 0xd0d0d0)) : Theme.faint)
            .frame(width: 32, height: 32)
            .background(Circle().fill(configuration.isPressed ? Theme.line : hovering ? Theme.raised : .clear))
            .contentShape(Circle())
            .onHover { hovering = enabled && $0 }
            .pointerCursor()
    }
}

/// Board colours, each shown as a little two-square swatch.
private struct ThemeMenu: View {
    @Environment(AppState.self) private var state
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: { Image(systemName: "paintpalette.fill") }
            .buttonStyle(PillButtonStyle())
            .help("Board colours")
            .popover(isPresented: $open, arrowEdge: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(BoardTheme.all) { theme in
                        Button { state.theme = theme; open = false } label: {
                            HStack(spacing: 8) {
                                HStack(spacing: 0) {
                                    Rectangle().fill(theme.light)
                                    Rectangle().fill(theme.dark)
                                }
                                .frame(width: 26, height: 14)
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                                Text(theme.label)
                                Spacer()
                                if state.theme == theme { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                            }
                            .frame(width: 150)
                        }
                        .buttonStyle(MenuRowStyle())
                    }
                }
                .padding(8)
                .background(Theme.card)
            }
    }
}
