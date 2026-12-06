import SwiftUI

/// A depth picked one ply at a time: − 18 +, in the same well as the line count chips.
struct DepthStepper: View {
    let value: Int
    let range: ClosedRange<Int>
    let set: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            step("minus", to: value - 1)
            Text("\(value)").font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.text)
                .frame(width: 30)
                .contentTransition(.numericText())
                .animation(Theme.snap, value: value)
            step("plus", to: value + 1)
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.well))
    }

    private func step(_ symbol: String, to next: Int) -> some View {
        StepButton(symbol: symbol, enabled: range.contains(next)) { set(next) }
    }
}

private struct StepButton: View {
    let symbol: String
    let enabled: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(enabled ? (hovering ? Theme.text : Theme.dim) : Theme.faint.opacity(0.5))
                .frame(width: 24, height: 22)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(hovering && enabled ? Theme.raised : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { hovering = $0 }
        .pointerCursor()
    }
}
