import SwiftUI

extension View {
    /// The hand cursor while the pointer is over this: it can be clicked.
    func pointerCursor() -> some View {
        onContinuousHover { phase in
            switch phase {
            case .active: NSCursor.pointingHand.set()
            case .ended: NSCursor.arrow.set()
            }
        }
    }

    /// A rounded charcoal card, the site's basic container.
    func card(padding: CGFloat = 14) -> some View {
        self.padding(padding)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
    }
}

/// A flat button: text or a symbol on a soft hover fill, never a native bezel.
struct FlatButtonStyle: ButtonStyle {
    var prominent = false
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(12.5, .medium))
            .foregroundStyle(prominent ? Color.white : Theme.text)
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill(pressed: configuration.isPressed)))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(enabled ? 1 : 0.4)
            .animation(Theme.snap, value: configuration.isPressed)
            .animation(Theme.snap, value: hovering)
            .onHover { hovering = enabled && $0 }
            .pointerCursor()
    }

    private func fill(pressed: Bool) -> Color {
        if prominent { return Theme.accent.opacity(pressed ? 0.8 : hovering ? 0.92 : 1) }
        return pressed ? Theme.line : hovering ? Theme.raised : Theme.card
    }
}

/// A round dark button with a symbol, like the site's board navigation.
struct RoundButtonStyle: ButtonStyle {
    var size: CGFloat = 36
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(enabled ? Theme.text : Theme.faint)
            .frame(width: size, height: size)
            .background(Circle().fill(configuration.isPressed ? Theme.line : hovering ? Theme.raised : Theme.card))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .contentShape(Circle())
            .animation(Theme.snap, value: configuration.isPressed)
            .animation(Theme.snap, value: hovering)
            .onHover { hovering = enabled && $0 }
            .pointerCursor()
    }
}

/// A bare symbol that lights up under the pointer, for title-bar buttons.
struct IconButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(hovering ? Theme.text : Theme.dim)
            .frame(width: 28, height: 28)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(configuration.isPressed ? Theme.line : hovering ? Theme.raised : .clear))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(Theme.snap, value: hovering)
            .pointerCursor()
    }
}

/// The site's violet on/off pill.
struct Switch: View {
    @Binding var isOn: Bool

    var body: some View {
        Capsule()
            .fill(isOn ? Theme.accent : Theme.line)
            .frame(width: 36, height: 20)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle().fill(.white).frame(width: 16, height: 16).padding(2)
                    .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            }
            .contentShape(Capsule())
            .onTapGesture { withAnimation(Theme.snap) { isOn.toggle() } }
            .pointerCursor()
    }
}

/// A row of choices, one picked, like Reel's VIDEO / SCRIPT switch.
struct Segmented<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var value: Value

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { option, label in
                Text(label)
                    .font(Theme.caps(10)).tracking(0.8)
                    .foregroundStyle(option == value ? Theme.text : Theme.dim)
                    .padding(.horizontal, 9).frame(height: 22)
                    .background(RoundedRectangle(cornerRadius: 5).fill(option == value ? Theme.raised : .clear))
                    .contentShape(Rectangle())
                    .onTapGesture { value = option }
                    .pointerCursor()
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7).fill(Theme.well))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.hairline))
    }
}

/// A key cap, for showing shortcuts.
struct Keycap: View {
    let keys: String
    var body: some View {
        Text(keys).font(Theme.mono(10.5)).foregroundStyle(Theme.dim)
            .padding(.horizontal, 5).frame(height: 18)
            .background(RoundedRectangle(cornerRadius: 4).stroke(Theme.hairline))
    }
}
