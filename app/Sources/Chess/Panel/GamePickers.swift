import SwiftUI

/// The clock and colour pickers a new game starts from, against a bot or a
/// person on this network.
struct ClockGrid: View {
    let clocks: [MatchClock]
    @Binding var choice: MatchClock

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(clocks, id: \.self) { clock in
                Chip(text: clock.label, selected: clock == choice) { choice = clock }
            }
        }
    }
}

struct PlayColourRow: View {
    @Binding var choice: PlayColour

    var body: some View {
        HStack(spacing: 6) {
            ForEach(PlayColour.allCases, id: \.self) { colour in
                Chip(text: colour.rawValue.capitalized, selected: colour == choice) { choice = colour }
            }
        }
    }
}

/// A small pickable pill.
struct Chip: View {
    let text: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Text(text)
            .font(Theme.ui(12, .semibold).monospacedDigit())
            .foregroundStyle(selected ? Theme.chipText : Theme.text)
            .frame(maxWidth: .infinity).frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(selected ? Theme.chip : hovering ? Theme.raised : Theme.well))
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .onHover { hovering = $0 }
            .pointerCursor()
    }
}

/// A person's mark: their initial on a soft colour picked from their name,
/// so the same person always looks the same.
struct PersonAvatar: View {
    let name: String
    let size: CGFloat

    private static let tints: [UInt32] = [0x8FE3B0, 0xB3B5FF, 0x66E0DF, 0xEFBB88, 0xFF937F, 0xE0A3F5]

    var body: some View {
        let tint = Self.tints[abs(name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }) % Self.tints.count]
        Circle()
            .fill(Color(hex: tint))
            .overlay(Text(String(name.prefix(1)).uppercased())
                .font(.system(size: size * 0.46, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.chipText))
            .frame(width: size, height: size)
    }
}
