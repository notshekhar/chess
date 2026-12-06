import SwiftUI

/// Moving pieces: click-to-move, drag and drop, promotion, and the
/// right-click arrows and marks used while thinking.
extension AppState {
    /// Squares the selected piece can go to.
    var targets: [Int] {
        guard let selected, let position else { return [] }
        return isPremoveTurn ? premoveTargets(from: selected) : position.targets(from: selected)
    }

    func canPick(_ square: Int) -> Bool {
        if isPremoveTurn { return canPremove(square) }
        // Play and Local boards take moves only in their running game.
        guard !isGamePage || match?.isRunning == true, matchAllowsMove, puzzleAllowsMove, let position, !position.isOver, let code = placement(of: fen)[square] else { return false }
        return code.hasPrefix(position.whiteToMove ? "w" : "b")
    }

    /// A click: select a piece, move the selected one, or clear the selection.
    func tap(_ square: Int) {
        if let from = selected, targets.contains(square) {
            attempt(from: from, to: square, dragged: false)
        } else if canPick(square), selected != square {
            selected = square
        } else {
            selected = nil
            cancelPremove()
        }
    }

    /// A drop at the end of a drag. Dropping where it started keeps the selection.
    func drop(from: Int, to: Int) {
        guard from != to else { return }
        attempt(from: from, to: to, dragged: true)
    }

    func attempt(from: Int, to: Int, dragged: Bool) {
        if isPremoveTurn { return queuePremove(from: from, to: to, animated: !dragged) }
        guard let position, position.targets(from: from).contains(to) else {
            selected = nil
            return
        }
        if dragged { holdDropped(from: from, to: to) }
        if position.isPromotion(from: from, to: to) {
            selected = nil
            promotion = (from, to)
            return
        }
        play(Square.name(from) + Square.name(to), animated: !dragged)
    }

    func promote(to piece: Character) {
        guard let promotion else { return }
        play(Square.name(promotion.from) + Square.name(promotion.to) + String(piece), animated: false)
    }

    func cancelPromotion() {
        promotion = nil
        redrawPieces(animated: true)
    }

    /// A dragged piece stays where it was let go while the engine confirms the
    /// move. Without this it snaps home on release and only jumps across when
    /// the reply lands, which is slow after the app has sat idle.
    private func holdDropped(from: Int, to: Int) {
        var board = Dictionary(uniqueKeysWithValues: tracker.pieces.map { ($0.square, $0.code) })
        guard let code = board.removeValue(forKey: from) else { return }
        board[to] = code
        movePieces(to: board, animated: false)
    }

    /// Plays a move from the current node, into the tree (a new variation if
    /// it differs from what follows).
    func play(_ uci: String, animated: Bool = true) {
        let parent = current
        let fen = fen
        let spent = Date().timeIntervalSince(turnStarted)
        let home = boardPage
        Task {
            do {
                let ply = try await client.call("play", ["fen": fen, "uci": uci], as: Ply.self)
                onBoard(home) { commit(ply, after: parent, spent: spent, animated: animated) }
            } catch {
                notice = error.localizedDescription
                redrawPieces(animated: true)
            }
        }
    }

    /// A move you made lands in the game it was made in: the match, the puzzle, or the tree.
    private func commit(_ ply: Ply, after parent: Int, spent: TimeInterval, animated: Bool) {
        if let match, match.isRunning, parent == match.tip { return commitMatchMove(ply, after: parent, animated: animated) }
        if let puzzle, !puzzle.isOver, parent == puzzle.tip { return commitPuzzleMove(ply, after: parent, animated: animated) }
        let id = tree.add(ply, after: parent)
        recordThinkTime(spent, for: id)
        go(to: id, animated: animated)
    }

    /// Plays an engine line up to and including its index-th move.
    func playLine(_ pv: [String], through index: Int) {
        // In a live bot game every move goes through the clocks.
        guard index < pv.count, match?.isRunning != true else { return }
        let start = current
        let startFen = fen
        let home = boardPage
        Task {
            var plies: [Ply] = []
            var fen = startFen
            for uci in pv[...index] {
                guard let ply = try? await client.call("play", ["fen": fen, "uci": uci], as: Ply.self) else { break }
                plies.append(ply)
                fen = ply.fen
            }
            onBoard(home) {
                let end = plies.reduce(start) { parent, ply in tree.add(ply, after: parent) }
                go(to: end)
            }
        }
    }

    // MARK: Right-click marks

    /// Right-drag from one square to another toggles an arrow; on one square, a mark.
    func annotate(from: Int, to: Int) {
        // A right-click first takes back a queued premove, as on the sites.
        if !premoves.isEmpty { return cancelPremove() }
        if from == to {
            if userMarks.contains(from) { userMarks.remove(from) } else { userMarks.insert(from) }
        } else if let i = userArrows.firstIndex(of: UserArrow(from: from, to: to)) {
            userArrows.remove(at: i)
        } else {
            userArrows.append(UserArrow(from: from, to: to))
        }
    }

    /// A left click wipes the right-click drawings, like on the site.
    func clearAnnotations() {
        guard !userArrows.isEmpty || !userMarks.isEmpty else { return }
        userArrows = []
        userMarks = []
    }

    /// Escape: drawings and the selection.
    func clearMarks() {
        clearAnnotations()
        cancelPremove()
        selected = nil
    }
}
