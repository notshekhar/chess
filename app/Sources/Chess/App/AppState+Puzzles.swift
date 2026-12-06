import SwiftUI

/// Puzzles: the panel beside the board picks one near your puzzle rating,
/// the opponent's move plays, and you find the rest. A wrong move is taken
/// back and you can try again, but only a clean solve (no misses, hints or
/// solution) counts as solved. The engine stays off until it's over.
extension AppState {
    /// The pause before the opponent's move, so you see the position first.
    static let puzzleReplyDelay: Duration = .milliseconds(550)
    /// How long a wrong move stays on the board before it's taken back.
    static let puzzleTakeBackDelay: Duration = .milliseconds(700)

    func openPuzzles() {
        showBotPicker = false
        editingBoard = nil
        refreshPuzzleProgress()
        turn(to: .puzzles)
        if puzzle == nil { nextPuzzle() }
    }

    /// Back to the analysis cards, with the puzzle's position still on the board.
    func closePuzzles() {
        turn(to: .analyse)
        if let session = puzzle, !session.isOver { puzzle = nil }
        restoreEngineAfterPuzzle()
    }

    /// Another game is coming onto the board: the puzzle and its panel go.
    func leavePuzzles() {
        guard puzzle != nil || page == .puzzles else { return }
        puzzle = nil
        if page == .puzzles { page = .analyse }
        restoreEngineAfterPuzzle()
    }

    /// Leaves the panel to analyse the finished puzzle with the engine.
    func analysePuzzle() {
        turn(to: .analyse)
        restoreEngineAfterPuzzle()
        startReview()
    }

    func nextPuzzle() {
        let query: [String: Any] = ["rating": puzzleProgress.rating, "theme": puzzleTheme, "seen": puzzleProgress.seen]
        fetchPuzzle("puzzleNext", query)
    }

    func dailyPuzzle() {
        let day = DateFormatter()
        day.dateFormat = "yyyy-MM-dd"
        fetchPuzzle("puzzleDaily", ["day": day.string(from: Date())])
    }

    /// A puzzle from the path, tried again as practice: no new tile, and
    /// the rating doesn't move, so the first try's result stands.
    func retryPuzzle(_ id: String) {
        guard puzzle?.puzzle.id != id || puzzle?.isOver == true else { return }
        fetchPuzzle("puzzleByID", ["id": id], retry: true)
    }

    /// Back to the puzzle's first position, any time. A result already
    /// recorded stays the only one: a restart never counts as a new attempt.
    func restartPuzzle() {
        guard let old = puzzle else { return }
        start(old.puzzle, retry: old.isRetry)
        puzzle?.recorded = old.recorded
        puzzle?.missed = old.missed
        puzzle?.ratingChange = old.ratingChange
    }

    private func fetchPuzzle(_ method: String, _ params: [String: Any], retry: Bool = false) {
        Task {
            do {
                let next = try await client.call(method, params, as: Puzzle.self)
                // Left Puzzles while it was on its way (opened a game, say): it isn't wanted now.
                guard page == .puzzles else { return }
                start(next, retry: retry)
            } catch {
                notice = error.localizedDescription
            }
        }
    }

    /// Sets the puzzle's position, your side at the bottom, then plays the opponent's move.
    private func start(_ next: Puzzle, retry: Bool = false) {
        if !puzzleHoldsEngine {
            engineBeforePuzzle = live.enabled
            puzzleHoldsEngine = true
        }
        // The puzzle comes first, so no search (not even the eval bar's) sees its position.
        var session = PuzzleSession(puzzle: next)
        session.isRetry = retry
        session.recorded = retry
        puzzle = session
        setEngine(false)
        present(LoadedGame(tags: ["Event": "Puzzle \(next.id)", "Site": "lichess.org/training/\(next.id)"],
                           startFen: next.fen, plies: [], result: "*"))
        flipped = !next.solverIsWhite
        playPuzzleReply()
    }

    /// Whether the board takes a move: during a puzzle only yours, from its last move.
    var puzzleAllowsMove: Bool {
        guard let session = puzzle, !session.isOver else { return true }
        return session.phase == .solving && current == session.tip
    }

    /// A move you played from the puzzle's last position.
    func commitPuzzleMove(_ ply: Ply, after parent: Int, animated: Bool) {
        guard var session = puzzle, session.phase == .solving, let expected = session.expected else {
            return redrawPieces(animated: true)  // a held drop goes back
        }
        let id = tree.add(ply, after: parent)
        go(to: id, animated: animated)
        // Any mate solves it, as on Lichess: a puzzle can have more than one.
        if ply.uci == expected || ply.mate {
            session.step += 1
            session.tip = id
            let done = ply.mate || session.step >= session.puzzle.moves.count
            session.phase = done ? .solved : .correct
            puzzle = session
            if done { finishPuzzle() } else { playPuzzleReply() }
        } else {
            session.phase = .wrong
            puzzle = session
            missPuzzle()
            takeBack(to: parent)
        }
    }

    /// The opponent's next move from the solution.
    private func playPuzzleReply() {
        guard let session = puzzle, let uci = session.expected else { return }
        let tip = session.tip
        Task {
            try? await Task.sleep(for: Self.puzzleReplyDelay)
            guard var session = puzzle, session.tip == tip,
                  let ply = try? await client.call("play", ["fen": tree[tip].fen, "uci": uci], as: Ply.self) else { return }
            let id = tree.add(ply, after: tip)
            if current == tip { go(to: id) } else { inspect(id) }
            session.tip = id
            session.step += 1
            session.phase = .solving
            puzzle = session
        }
    }

    private func takeBack(to parent: Int) {
        Task {
            try? await Task.sleep(for: Self.puzzleTakeBackDelay)
            guard var session = puzzle, session.phase == .wrong else { return }
            go(to: parent)
            session.phase = .solving
            puzzle = session
        }
    }

    /// First a ring on the piece to move, then the move itself as an arrow.
    func puzzleHint() {
        guard var session = puzzle, session.phase == .solving, let uci = session.expected else { return }
        session.hints += 1
        puzzle = session
        missPuzzle()
        if current != session.tip { go(to: session.tip) }
        let from = Square.index(String(uci.prefix(2))), to = Square.index(String(uci.dropFirst(2).prefix(2)))
        if session.hints == 1 { userMarks = [from] } else { userArrows = [UserArrow(from: from, to: to)] }
    }

    /// Plays out the rest of the solution, both sides, and ends the puzzle unsolved.
    func showPuzzleSolution() {
        guard var session = puzzle, !session.isOver else { return }
        session.phase = .failed
        puzzle = session
        missPuzzle()
        let rest = Array(session.puzzle.moves[session.step...])
        var parent = session.tip
        Task {
            if current != parent { go(to: parent) }
            for uci in rest {
                try? await Task.sleep(for: Self.puzzleReplyDelay)
                guard puzzle?.puzzle.id == session.puzzle.id,
                      let ply = try? await client.call("play", ["fen": tree[parent].fen, "uci": uci], as: Ply.self) else { return }
                parent = tree.add(ply, after: parent)
                go(to: parent)
            }
            puzzle?.tip = parent
            restoreEngineAfterPuzzle()
        }
    }

    /// The first slip on a puzzle is what counts: it's recorded as failed there and then.
    private func missPuzzle() {
        guard var session = puzzle, !session.missed else { return }
        session.missed = true
        puzzle = session
        record(solved: false)
    }

    private func finishPuzzle() {
        if puzzle?.missed == false { record(solved: true) }
        celebrateSolve()
        restoreEngineAfterPuzzle()
    }

    /// A solved puzzle gets the brilliant move's board effect in green around
    /// the last move, the brilliant chime as the wave starts, then the
    /// solved card on the board (PuzzleSolvedCard).
    private func celebrateSolve() {
        guard let last = puzzle.flatMap({ tree[$0.tip].ply }) else { return }
        let party = BrilliantCelebration(from: last.from, to: last.to, start: Date(), wash: .solved)
        run(party)
        chimeAtTouchdown(of: party)
    }

    func dismissSolvedCard() { puzzle?.cardDismissed = true }

    /// Saves the result; the rating only moves on a puzzle's first try.
    private func record(solved: Bool) {
        guard var session = puzzle, !session.recorded else { return }
        let firstTry = !puzzleProgress.seen.contains(session.puzzle.id)
        let before = puzzleProgress.rating
        let after = firstTry ? PuzzleRating.after(before, attempts: puzzleProgress.attempts, puzzle: session.puzzle.rating, solved: solved) : before
        session.recorded = true
        session.ratingChange = firstTry ? after - before : nil
        puzzle = session
        do {
            try store.recordPuzzle(session.puzzle.id, solved: solved, puzzleRating: session.puzzle.rating, ratingAfter: after)
        } catch {
            notice = error.localizedDescription
        }
        refreshPuzzleProgress()
    }

    /// Clears every puzzle result and starts again from the first tile at 1500.
    func resetPuzzleProgress() {
        do {
            try store.resetPuzzles()
        } catch {
            notice = error.localizedDescription
            return
        }
        refreshPuzzleProgress()
        nextPuzzle()
    }

    func refreshPuzzleProgress() {
        if let progress = try? store.puzzleProgress() { puzzleProgress = progress }
    }

    /// Gives the engine back as it was before the first puzzle.
    private func restoreEngineAfterPuzzle() {
        guard puzzleHoldsEngine else { return }
        puzzleHoldsEngine = false
        if engineBeforePuzzle, !live.enabled { setEngine(true) } else { restartAnalysis() }
    }
}

extension AppState {
    /// A tab that analyses the board was opened while a puzzle was on it:
    /// the puzzle's position stays, and the engine comes back.
    func leavePuzzlesForAnalysis() {
        if page == .puzzles { open(.analyse) }
    }
}
