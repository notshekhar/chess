import SwiftUI

/// Makes or changes a board of your own: a name and four colours (the
/// squares, and the last-move tint on each), picked from swatches or typed
/// as hex, with the board drawn live as you go.
struct BoardEditor: View {
    @Environment(AppState.self) private var state
    let done: () -> Void
    private let id: String
    @State private var name: String
    @State private var colours: [UInt32]
    @State private var picking = 0

    private static let roles = ["Light squares", "Dark squares", "Last move on light", "Last move on dark"]

    init(board: BoardTheme, done: @escaping () -> Void) {
        id = board.id
        _name = State(initialValue: board.label)
        _colours = State(initialValue: [board.lightHex, board.darkHex, board.moveOnLightHex, board.moveOnDarkHex])
        self.done = done
    }

    /// A new board to start from: the one in use, under a new id and no name.
    static func blank(from board: BoardTheme) -> BoardTheme {
        BoardTheme(id: BoardTheme.customPrefix + UUID().uuidString.prefix(8).lowercased(), label: "",
                   lightHex: board.lightHex, darkHex: board.darkHex,
                   moveOnLightHex: board.moveOnLightHex, moveOnDarkHex: board.moveOnDarkHex)
    }

    private var board: BoardTheme {
        BoardTheme(id: id, label: name.trimmingCharacters(in: .whitespaces), lightHex: colours[0], darkHex: colours[1],
                   moveOnLightHex: colours[2], moveOnDarkHex: colours[3])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BoardSample(theme: board, squares: 6).frame(height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            NameField(name: $name)
            VStack(spacing: 2) {
                ForEach(Self.roles.indices, id: \.self) { i in
                    ColourRow(title: Self.roles[i], colour: $colours[i], picked: picking == i) { picking = i }
                }
            }
            SwatchGrid(chosen: colours[picking]) { colours[picking] = $0 }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Spacer()
                Button("Cancel", action: done).buttonStyle(FlatButtonStyle())
                Button {
                    state.saveBoard(board)
                    done()
                } label: { Text("Save board").foregroundStyle(.white) }
                    .buttonStyle(FlatButtonStyle(prominent: true))
                    .disabled(board.label.isEmpty)
            }
        }
    }
}

private struct NameField: View {
    @Binding var name: String
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Name your board", text: $name)
            .textFieldStyle(.plain).font(Theme.ui(13))
            .focused($focused)
            .padding(.horizontal, 10).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(focused ? Theme.raised : Theme.well))
            .onAppear { focused = name.isEmpty }
    }
}

/// One of the four colours: its role, a chip, and its hex to type over.
private struct ColourRow: View {
    let title: String
    @Binding var colour: UInt32
    let picked: Bool
    let pick: () -> Void
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: colour))
                .frame(width: 22, height: 22)
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(.white.opacity(0.15)))
            Text(title).font(Theme.ui(12.5)).foregroundStyle(picked ? Theme.text : Theme.dim)
            Spacer()
            TextField("", text: $text)
                .textFieldStyle(.plain).font(Theme.mono(11.5)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.trailing).frame(width: 70)
                .focused($typing)
                .onSubmit(commit)
                .onChange(of: typing) { if !typing { commit() } }
        }
        .padding(.horizontal, 8).frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(picked ? Theme.raised : .clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: pick)
        .pointerCursor()
        .onAppear { text = HexColour.format(colour) }
        .onChange(of: colour) { text = HexColour.format(colour) }
    }

    /// Takes the typed hex if it reads as a colour, else puts the old one back.
    private func commit() {
        if let parsed = HexColour.parse(text) { colour = parsed }
        text = HexColour.format(colour)
    }
}

/// Ready-made colours for the picked role: lights, darks and tints.
private struct SwatchGrid: View {
    let chosen: UInt32
    let choose: (UInt32) -> Void

    private static let swatches: [UInt32] = [
        0xEEEED2, 0xF0D9B5, 0xE8EDF9, 0xDEE3E6, 0xC9C9C9, 0xADAFE0, 0xB0A5CB, 0xC9AF8A,
        0x769656, 0xB58863, 0x7A98C6, 0x8CA2AD, 0x555555, 0x5C44D9, 0x8472AC, 0x9E6C47,
        0xF6F669, 0xBACA2B, 0xE797ED, 0xBBB1FF, 0x5F8F3C, 0x9BC7FF, 0xF4A462, 0xEF6F6C,
    ]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
            ForEach(Self.swatches, id: \.self) { colour in
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: colour))
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(colour == chosen ? Theme.text : .clear, lineWidth: 2).padding(-2.5))
                    .onTapGesture { choose(colour) }
                    .pointerCursor()
            }
        }
        .padding(.horizontal, 3)
    }
}

/// Colours as "#RRGGBB" text and back.
enum HexColour {
    static func format(_ colour: UInt32) -> String { String(format: "#%06X", colour) }

    /// Reads "#abc", "abc", "#aabbcc" or "aabbcc".
    static func parse(_ text: String) -> UInt32? {
        var digits = text.trimmingCharacters(in: .whitespaces).uppercased()
        if digits.hasPrefix("#") { digits.removeFirst() }
        if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
        guard digits.count == 6 else { return nil }
        return UInt32(digits, radix: 16)
    }
}

/// A corner of a board in a theme's colours, with a move tinted on it.
struct BoardSample: View {
    let theme: BoardTheme
    var squares = 4

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size.width / CGFloat(squares)
            let rows = Int((proxy.size.height / size).rounded(.up))
            Canvas { context, _ in
                for row in 0..<rows {
                    for column in 0..<squares {
                        let index = row * 8 + column
                        let moved = row == 1 && column == 1 || row == 2 && column == 2
                        context.fill(Path(CGRect(x: CGFloat(column) * size, y: CGFloat(row) * size, width: size, height: size)),
                                     with: .color(moved ? theme.move(index) : theme.square(index)))
                    }
                }
            }
        }
    }
}

/// Two pieces of a set on the board in use.
struct PieceSample: View {
    let set: PieceSet
    let theme: BoardTheme

    var body: some View {
        HStack(spacing: 0) {
            piece("wN", on: theme.light)
            piece("bQ", on: theme.dark)
        }
    }

    private func piece(_ code: String, on colour: Color) -> some View {
        colour.overlay {
            Image(nsImage: PieceImages.image(code, in: set)).resizable().interpolation(.high).padding(4)
                .aspectRatio(1, contentMode: .fit)
        }
    }
}
