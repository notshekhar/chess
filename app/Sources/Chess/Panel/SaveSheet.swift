import SwiftUI

/// The name box ⌘S opens: the suggested or last name, selected and ready to
/// type over; Return saves, Escape cancels.
struct SaveSheet: View {
    @Environment(AppState.self) private var state
    @State private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(state.savedID == nil ? "Save game" : "Update saved game")
                    .font(Theme.ui(15, .semibold)).foregroundStyle(Theme.text)
                Spacer()
                Button { cancel() } label: { Image(systemName: "xmark") }.buttonStyle(IconButtonStyle())
            }
            Text("Name it so you can find it in the sidebar. Every line, the review and the engine's work are kept.")
                .font(Theme.ui(12)).foregroundStyle(Theme.dim)
            TextField("Game name", text: $name)
                .textFieldStyle(.plain)
                .font(Theme.ui(14, .medium))
                .padding(.horizontal, 11).frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.well))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(focused ? Theme.accent : Theme.line))
                .focused($focused)
                .onSubmit { save() }
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { cancel() }.buttonStyle(FlatButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Save") { save() }.buttonStyle(FlatButtonStyle(prominent: true))
            }
        }
        .padding(18)
        .frame(width: 420)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
        .onAppear {
            name = state.savePrompt ?? ""
            focused = true
        }
    }

    private func save() { state.saveGame(named: name) }
    private func cancel() { state.savePrompt = nil }
}
