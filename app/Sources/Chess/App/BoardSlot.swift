import Foundation

/// One page's board: its game, where you are in it, what's played or solved
/// on it, its review and searches. Analyse, Play, Local and Puzzles each keep
/// one; AppState's own properties hold the board on screen and the others
/// wait in `parkedBoards` (docs/chess/pages.md).
struct BoardSlot {
    var tree = GameTree(startFen: AppState.startFen)
    var current = GameTree.root
    var tags: [String: String] = [:]
    var result = "*"
    var thinkTimes: [Int: Double] = [:]
    var turnStarted = Date()
    var flipped = false
    var selected: Int?
    var userArrows: [UserArrow] = []
    var userMarks: Set<Int> = []
    var confetti: Date?
    var match: Match?
    var premoves: [Premove] = []
    var puzzle: PuzzleSession?
    var review = ReviewState()
    var analysis: Analysis?
    var finished: [String: Analysis] = [:]
    var wentDeeper = false
    var savedID: Int64?
    var savedTitle: String?
    var historyID: Int64?
    var following: LiveFollow?
    var keptLocalRecord: LocalGameRecord?
}

extension AppState {
    /// The pages with a board of their own. Settings shows whichever was up last.
    static let boardPages: Set<Page> = [.analyse, .play, .local, .puzzles]

    /// Play and Local boards belong to their games: no engine, eval or review there.
    var isGamePage: Bool { boardPage == .play || boardPage == .local }

    /// A Play or Local board with no game on it: a backdrop that doesn't
    /// time, take moves or offer to be saved.
    var boardIsBackdrop: Bool { isGamePage && match == nil && historyID == nil }

    /// Puts the board of `next` on screen, parking the one shown.
    func showBoard(of next: Page) {
        guard Self.boardPages.contains(next), next != boardPage else { return }
        parkShownBoard()
        shownBoard = parkedBoards.removeValue(forKey: next) ?? BoardSlot()
        boardPage = next
        resumeShownBoard()
    }

    /// Runs `work` against `page`'s board, shown or parked: a bot's reply, a
    /// network move, a flag or a review result for a board you've left. A
    /// parked board is swapped in and out within this one main-actor step, so
    /// the screen never sees it, and Stockfish keeps searching the shown one.
    /// Async work captures `boardPage` before it waits and comes back through
    /// here; work that only reads a parked board uses `board(of:)` instead.
    @discardableResult
    func onBoard<T>(_ page: Page, _ work: () -> T) -> T {
        guard page != boardPage else { return work() }
        flushAutosave()
        let shown = shownBoard, shownPage = boardPage
        // What's drawn and moving on screen stays as it is.
        let drawn = (tracker, hero, celebration, promotion)
        shownBoard = parkedBoards[page] ?? BoardSlot()
        // Swapping it in isn't a change: only what `work` does is saved.
        autosave?.cancel()
        autosave = nil
        boardPage = page
        workingOffscreen = true
        let answer = work()
        flushAutosave()
        parkedBoards[page] = shownBoard
        shownBoard = shown
        boardPage = shownPage
        workingOffscreen = false
        (tracker, hero, celebration, promotion) = drawn
        // The shown board was saved before the swap; putting it back changed nothing to save.
        autosave?.cancel()
        autosave = nil
        return answer
    }

    /// `page`'s board as it stands, shown or parked, to read.
    func board(of page: Page) -> BoardSlot {
        page == boardPage ? shownBoard : parkedBoards[page] ?? BoardSlot()
    }

    /// The match on `page`'s board, shown or parked.
    func match(on page: Page) -> Match? {
        page == boardPage ? match : parkedBoards[page]?.match
    }

    /// The page whose board is running review `id`, if it's one of ours.
    func page(reviewing id: Int) -> Page? {
        if review.id == id { return boardPage }
        return parkedBoards.first { $0.value.review.id == id }?.key
    }

    private func parkShownBoard() {
        flushAutosave()
        parkedBoards[boardPage] = shownBoard
    }

    /// The shown board's search and live follow pick up where they were.
    private func resumeShownBoard() {
        settleAfterSwap()
        if engineRunning { analyse() } else { client.fire("stop") }
        // The old poll stopped when its board was parked; a new one catches up at once.
        if let follow = following { self.follow(follow.link, lastMove: follow.lastMoveSeen, checkNow: true) }
    }

    /// Pieces drawn where the newly shown board has them, no save pending for
    /// it (it was saved before it was parked), nothing half-dragged or mid-celebration.
    private func settleAfterSwap() {
        autosave?.cancel()
        autosave = nil
        promotion = nil
        hero = nil
        celebration = nil
        tracker = PieceTracker()
        tracker.update(to: placement(of: fen))
    }

    private func flushAutosave() {
        if autosave != nil { saveShownGame() }
    }

    private var shownBoard: BoardSlot {
        get {
            BoardSlot(tree: tree, current: current, tags: tags, result: result, thinkTimes: thinkTimes,
                      turnStarted: turnStarted, flipped: flipped, selected: selected, userArrows: userArrows,
                      userMarks: userMarks, confetti: confetti, match: match, premoves: premoves, puzzle: puzzle,
                      review: review, analysis: live.analysis, finished: live.finished, wentDeeper: live.wentDeeper,
                      savedID: savedID, savedTitle: savedTitle, historyID: historyID, following: following,
                      keptLocalRecord: keptLocalRecord)
        }
        set {
            // The tree first: `current` must always be a node it has.
            tree = newValue.tree
            current = newValue.current
            tags = newValue.tags
            result = newValue.result
            thinkTimes = newValue.thinkTimes
            turnStarted = newValue.turnStarted
            flipped = newValue.flipped
            selected = newValue.selected
            userArrows = newValue.userArrows
            userMarks = newValue.userMarks
            confetti = newValue.confetti
            match = newValue.match
            premoves = newValue.premoves
            puzzle = newValue.puzzle
            review = newValue.review
            live.analysis = newValue.analysis
            live.finished = newValue.finished
            live.wentDeeper = newValue.wentDeeper
            savedID = newValue.savedID
            savedTitle = newValue.savedTitle
            historyID = newValue.historyID
            following = newValue.following
            keptLocalRecord = newValue.keptLocalRecord
        }
    }
}
