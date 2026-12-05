import Foundation

/// When the board makes a sound, as on taketaketake.com: every move as it
/// lands, brilliant moves with their own run-up and landing, a new game, and
/// a clock running low.
extension AppState {
    func toggleSound() { soundEnabled.toggle() }

    /// The sound for arriving at node `to` from node `from`. A step forward (or
    /// a jump) sounds the move that was made; a step back sounds a plain move.
    /// A celebrated move's `flight` gets the site's run-up and landing instead.
    func soundForStep(from: Int, to: Int, flight: HeroMove?) {
        guard soundEnabled, from != to, tree.nodes[from] != nil else { return }
        if tree[from].parent == to {
            sounds.play(.move)
            return
        }
        guard let ply = tree[to].ply else { return }
        if let flight {
            let (start, land): (Sound, Sound) = flight.style == .slam ? (.brilliantStart, .brilliant) : (.cinematicStart, .cinematicLand)
            sounds.playFlight(start, then: land, after: flight.landing)
        } else if crossedLowTime(at: to) {
            sounds.play(.lowOnTime)
        } else {
            sounds.play(Sound.of(ply))
        }
    }

    func soundForNewGame() {
        if soundEnabled { sounds.play(.gameStart) }
    }

    /// The mover's clock fell to the warning line with this move.
    private func crossedLowTime(at id: Int) -> Bool {
        guard let now = tree[id].ply?.clock, now >= 0, now <= SoundPlayer.lowTime else { return false }
        let white = tree.isWhiteMove(id)
        let earlier = tree.path(to: id).dropLast().last { tree.isWhiteMove($0) == white }
        guard let before = earlier.flatMap({ tree[$0].ply?.clock }), before >= 0 else { return false }
        return before > SoundPlayer.lowTime
    }
}
