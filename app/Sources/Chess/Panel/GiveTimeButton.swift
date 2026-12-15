import SwiftUI

/// "+ Time" in a local game: give the other player a minute, two or five.
struct GiveTimeButton: View {
    @Environment(AppState.self) private var state
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: { Label("Time", systemImage: "plus") }
            .buttonStyle(FlatButtonStyle())
            .disabled(!state.canGiveTime)
            .help("Give \(state.opponentName) more time")
            .popover(isPresented: $open, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("GIVE \(state.opponentName.uppercased())").font(Theme.caps(9.5)).tracking(1).foregroundStyle(Theme.faint)
                        .padding(.horizontal, 8).padding(.bottom, 2).lineLimit(1)
                    ForEach(AppState.timeGifts, id: \.self) { seconds in
                        Button { state.giveTime(seconds); open = false } label: {
                            HStack {
                                Text("+ \(AppState.giftLabel(seconds))")
                                Spacer()
                                Image(systemName: "clock").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.dim)
                            }
                            .frame(width: 160)
                        }
                        .buttonStyle(MenuRowStyle())
                    }
                }
                .padding(8)
                .background(Theme.card)
            }
    }
}
