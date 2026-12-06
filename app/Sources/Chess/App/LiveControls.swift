import SwiftUI

/// Shown while a game still being played is followed: a pulsing red dot and
/// LIVE. Clicking it stops following (the moves so far stay).
struct LivePill: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.stopFollowing() } label: {
            HStack(spacing: 6) {
                LiveDot()
                Text("LIVE").font(Theme.caps(10.5)).tracking(0.8).foregroundStyle(Theme.text)
            }
            .padding(.horizontal, 10).frame(height: 24)
            .background(Capsule().fill(Theme.fail.opacity(0.16)))
            .overlay(Capsule().stroke(Theme.fail.opacity(0.5)))
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help("Following this game as it's played; new moves appear every few seconds. Click to stop.")
    }
}

/// Checks the live game now, for when it looks stuck; spins while it does.
struct LiveSyncButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.syncLiveNow() } label: {
            Image(systemName: "arrow.triangle.2.circlepath")
                .rotationEffect(.degrees(state.liveSyncing ? 360 : 0))
                .animation(state.liveSyncing ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default,
                           value: state.liveSyncing)
        }
        .buttonStyle(IconButtonStyle())
        .disabled(state.liveSyncing)
        .help("Sync now: fetch the latest moves and clocks")
    }
}

/// A game still being played: a red dot that pulses, in the LIVE pill and the games list.
struct LiveDot: View {
    var size: CGFloat = 7

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.8)) { context in
            let on = Int(context.date.timeIntervalSinceReferenceDate / 0.8) % 2 == 0
            Circle().fill(Theme.fail).frame(width: size, height: size).opacity(on ? 1 : 0.35)
                .animation(.easeInOut(duration: 0.6), value: on)
        }
    }
}
