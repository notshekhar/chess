import SwiftUI

/// Everything a board shows: the game tree and where we are in it, the
/// board's pieces and marks, the live engine and the review. Split by job
/// into AppState+Moves, +Engine, +Review and +Import.
///
/// There are two: the window's (`shared`) and the menu bar app's (`menu`).
/// Each has its own game, page, puzzle and engine, so neither moves the
/// other; they share only the games library and the saved settings.
@Observable
@MainActor
final class AppState {
    static let shared = AppState(role: .window, library: .shared)
    /// Booted the first time the menu bar app opens.
    static let menu = AppState(role: .menu, library: .shared)

    /// Both boards, for settings that change on both at once.
    static var boards: [AppState] { [shared, menu] }

    enum Role { case window, menu }
    let role: Role
    /// The games both boards list; the window keeps its live games in sync.
    let library: GameLibrary
    @ObservationIgnored private var booted = false

    init(role: Role, library: GameLibrary) {
        self.role = role
        self.library = library
    }
    nonisolated static let startFen = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

    let client = EngineClient()
    var engineName: String?
    var engineProblem: String?

    // The game.
    /// Replacing the tree (a new game) resets `current` in the same change:
    /// views must never see a node id the tree doesn't have.
    var tree = GameTree(startFen: startFen) {
        didSet {
            if tree.nodes[current] == nil { current = GameTree.root }
            scheduleAutosave()
        }
    }
    var current = GameTree.root {
        didSet { scheduleAutosave() }
    }
    var tags: [String: String] = [:]
    var result = "*"
    var notice: String?
    /// Seconds spent on each move played on this board (loaded games use their clocks).
    var thinkTimes: [Int: Double] = [:]
    /// When the shown position came up: a move played now took the time since.
    var turnStarted = Date()

    // The board.
    var tracker = PieceTracker()
    var positions: [String: PositionInfo] = [:]
    var selected: Int?
    var promotion: (from: Int, to: Int)?
    var hero: HeroMove?
    var celebration: BrilliantCelebration?
    /// When confetti started falling over the board (a bot game you won).
    var confetti: Date?
    var userArrows: [UserArrow] = []
    var userMarks: Set<Int> = []
    var flipped = false

    // Which page the window shows (Page.swift), and where Appearance goes back to.
    var page = Page.analyse
    var pageBeforeSettings = Page.analyse
    /// The section Settings shows (SettingsNav).
    var settingsSection = SettingsSection.appearance
    /// Whose board the properties above hold: the page shown, or the last
    /// board page before Settings. The other pages' boards wait here (BoardSlot).
    var boardPage = Page.analyse
    var parkedBoards: [Page: BoardSlot] = [:]
    /// A parked board is swapped in for a moment (onBoard): no search starts for it.
    @ObservationIgnored var workingOffscreen = false

    // Appearance: the board, pieces and sounds in use, and every one to pick
    // from (AppState+Appearance). Your own live under ~/.chess.
    @ObservationIgnored let appearance = AppearanceStore()
    /// The board being made or changed in the Appearance panel; nil while its lists show.
    var editingBoard: BoardTheme?
    var customBoards: [BoardTheme] = []
    var pieceSets: [PieceSet] = [.builtIn]
    var soundSets: [SoundSet] = [.builtIn]
    var theme = BoardTheme.builtIn[0] {
        didSet { UserDefaults.standard.set(theme.id, forKey: Self.boardKey) }
    }
    var pieceSet = PieceSet.builtIn {
        didSet { UserDefaults.standard.set(pieceSet.id, forKey: Self.piecesKey) }
    }
    var soundSet = SoundSet.builtIn {
        didSet {
            sounds.use(soundSet)
            UserDefaults.standard.set(soundSet.id, forKey: Self.soundsKey)
        }
    }

    @ObservationIgnored let sounds = SoundPlayer()
    var soundEnabled = UserDefaults.standard.object(forKey: "soundEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(soundEnabled, forKey: "soundEnabled") }
    }

    // Playing a bot.
    var bots: [BotLevel] = []
    var match: Match? {
        didSet { if match?.isRunning != true { premoves = [] } }
    }
    /// Your queued premoves, played in order (AppState+Premove).
    var premoves: [Premove] = []
    /// The Play page shows the bot picker (it always does before a game).
    var showBotPicker = false
    var botChoice = UserDefaults.standard.string(forKey: "botLevel") ?? "club" {
        didSet { UserDefaults.standard.set(botChoice, forKey: "botLevel") }
    }
    var clockChoice = MatchClock.presets.first { $0.label == UserDefaults.standard.string(forKey: "botClock") } ?? MatchClock(minutes: 10, increment: 0) {
        didSet { UserDefaults.standard.set(clockChoice.label, forKey: "botClock") }
    }
    var colourChoice = PlayColour(rawValue: UserDefaults.standard.string(forKey: "botColour") ?? "") ?? .random {
        didSet { UserDefaults.standard.set(colourChoice.rawValue, forKey: "botColour") }
    }

    // Playing people on this network (AppState+Lan).
    var incomingChallenges: [LanChallenge] = []
    var outgoingChallenge: LanChallenge?
    /// The local game on the board, beside its Match.
    var localSession: LocalSession?
    /// A kept local game's record, opened from the games list: saved back with it.
    @ObservationIgnored var keptLocalRecord: LocalGameRecord?
    var lanClock = MatchClock.presets.first { $0.label == UserDefaults.standard.string(forKey: "lanClock") } ?? MatchClock(minutes: 10, increment: 0) {
        didSet { UserDefaults.standard.set(lanClock.label, forKey: "lanClock") }
    }
    var lanColour = PlayColour(rawValue: UserDefaults.standard.string(forKey: "lanColour") ?? "") ?? .random {
        didSet { UserDefaults.standard.set(lanColour.rawValue, forKey: "lanColour") }
    }

    // Puzzles.
    var puzzle: PuzzleSession?
    var puzzleProgress = PuzzleProgress()
    var puzzleTheme = UserDefaults.standard.string(forKey: "puzzleTheme") ?? "" {
        didSet { UserDefaults.standard.set(puzzleTheme, forKey: "puzzleTheme") }
    }

    var live = LiveState()
    /// How deep each search goes (Settings > Engine and Review).
    var depths = EngineDepths.saved()
    /// Which engine each search runs on (Settings > Engine and Review).
    var picks = EnginePicks.saved()
    /// The engines chess-engine offers (Settings > Engines), downloads under
    /// way by engine id, and why the last one failed.
    var engineList: [EngineInfo] = []
    var downloads: [String: EngineDownload] = [:]
    var engineFailures: [String: String] = [:]
    /// With the engine off, still search for the eval bar (no lines or arrows).
    var evalBarOnly = UserDefaults.standard.bool(forKey: "evalBarOnly") {
        didSet { UserDefaults.standard.set(evalBarOnly, forKey: "evalBarOnly") }
    }
    /// Arrows for every engine line, not just the best: 2, 3, 4, 5 on badges.
    var lineArrows = UserDefaults.standard.bool(forKey: "lineArrows") {
        didSet { UserDefaults.standard.set(lineArrows, forKey: "lineArrows") }
    }
    /// Show moves still in opening theory as Book (off: by their grade).
    var showBookMoves = UserDefaults.standard.bool(forKey: "showBookMoves") {
        didSet { UserDefaults.standard.set(showBookMoves, forKey: "showBookMoves") }
    }
    var review = ReviewState()
    /// Reviews of saved games still running after the board moved on, by review id.
    var backgroundReviews: [Int: BackgroundReview] = [:]
    var showImport = false
    var importTab = ImportTab.paste

    // Saved games.
    var savedID: Int64?
    /// The name the shown game was saved under.
    var savedTitle: String?
    /// The name being typed in the save box; nil while it's closed.
    var savePrompt: String?
    var savedGames: [SavedGameRow] {
        get { library.savedGames }
        set { library.savedGames = newValue }
    }
    /// Finished bot games, kept automatically; and which of them is on the board.
    var botGames: [SavedGameRow] {
        get { library.botGames }
        set { library.botGames = newValue }
    }
    /// Games against people on this network, finished or waiting to resume.
    var localGames: [SavedGameRow] {
        get { library.localGames }
        set { library.localGames = newValue }
    }
    /// The kept bot or local game on the board.
    var historyID: Int64?
    /// A save of the game on the board waiting for changes to settle (AppState+Autosave).
    @ObservationIgnored var autosave: Task<Void, Never>?
    var showSidebar = UserDefaults.standard.object(forKey: "showSidebar") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showSidebar, forKey: "showSidebar") }
    }

    func toggleSidebar() { showSidebar.toggle() }
    @ObservationIgnored private(set) lazy var chessCom = OnlineBrowser(site: .chessCom, client: client)
    @ObservationIgnored private(set) lazy var lichess = OnlineBrowser(site: .lichess, client: client)
    /// A live game being followed, if the board shows one. Saved with the
    /// game, so switching away and back picks the follow up again.
    var following: LiveFollow? {
        didSet { scheduleAutosave() }
    }
    /// The sync button's check is under way.
    var liveSyncing = false
    /// Moves that came into saved live games while they weren't on a board, by game.
    var unseenMoves: [Int64: Int] {
        get { library.unseenMoves }
        set { library.unseenMoves = newValue }
    }

    enum ImportTab: Hashable { case paste, chessCom, lichess, saved }

    func openImport(_ tab: ImportTab) {
        importTab = tab
        showImport = true
    }

    var node: GameTree.Node { tree[current] }
    var fen: String { node.fen }
    var position: PositionInfo? { positions[fen] }
    var lastMove: Ply? { node.ply }

    func boot() {
        guard !booted else { return }
        booted = true
        loadAppearance()
        live.lineCount = Self.savedLineCount
        tracker.update(to: placement(of: fen))
        refreshSaved()
        client.onEvent = { [weak self] name, data in self?.handle(event: name, data: data) }
        guard client.start() else {
            engineProblem = "chess-engine not found"
            return
        }
        // Only the window's board plays on the network; a screenshot run stays off it.
        if role == .window, !WindowShot.asked { startLan() }
        Task {
            do {
                engineName = try await client.call("hello", as: Hello.self).engine
                loadEngines()
                loadBots()
                resumeUnfinishedBotGame()
            } catch {
                engineProblem = error.localizedDescription
            }
            inspect(current)
            restartAnalysis()
            // One watcher for the shared library is enough.
            if role == .window { watchLiveGames() }
        }
    }

    func shutdown() { client.stop() }

    // MARK: Navigation

    /// Pieces slide like the site's: 150 ms, eased, a little longer for long
    /// moves (×0.7 at one square up to ×1.25).
    static func slide(longest: Int) -> Animation {
        Animation.timingCurve(0.33, 1, 0.68, 1, duration: 0.15 * min(1.25, 0.7 + 0.1 * Double(longest)))
    }

    /// Shows a node, with your queued premoves drawn on it at the game's last move.
    func go(to id: Int, animated: Bool = true) {
        guard tree.nodes[id] != nil else { return }
        var next = tracker
        let slide = Self.slide(longest: next.update(to: shownPlacement(at: id)))
        // Only the pieces ride the slide; everything else changes in place and
        // animates on its own terms, so stepping never reflows the window.
        // A celebrated move flies on its own timeline instead of sliding.
        let flight = animated ? heroMove(from: current, to: id, pieces: next) : nil
        show(next, sliding: animated && flight == nil ? slide : nil)
        soundForStep(from: current, to: id, flight: flight)
        hero = nil
        celebration = nil
        if let flight {
            celebrate(flight)
        } else if animated, tree[id].parent == current, let ply = tree[id].ply, ply.mate {
            celebrateMate(ply)
        } else if animated, id != current, id == tree.gameEnd, let ply = tree[id].ply {
            // Stepping or jumping onto how the game ended; `current` is still where you were.
            celebrateGameEnd(after: ply)
        }
        current = id
        turnStarted = Date()
        selected = nil
        promotion = nil
        userArrows = []
        userMarks = []
        inspect(id)
        restartAnalysis()
    }

    /// Moves the pieces to the shown position: the current node with your
    /// queued premoves on it (or back, once they're gone).
    func redrawPieces(animated: Bool) {
        movePieces(to: shownPlacement(at: current), animated: animated)
    }

    func movePieces(to board: [Int: String], animated: Bool) {
        var next = tracker
        let slide = Self.slide(longest: next.update(to: board))
        show(next, sliding: animated ? slide : nil)
    }

    /// Without a slide, pieces jump. That has to beat the window's implicit
    /// `.animation` modifiers too, or a late engine reply (an idle app's first
    /// move) can still slide a dropped piece across the board.
    private func show(_ next: PieceTracker, sliding slide: Animation?) {
        var transaction = Transaction(animation: slide)
        transaction.disablesAnimations = slide == nil
        withTransaction(transaction) { tracker = next }
    }

    func back() { if let parent = node.parent { go(to: parent) } }
    func forward() { if let next = node.children.first { go(to: next) } }
    func first() { go(to: GameTree.root) }
    func last() { go(to: tree.line(through: current).last ?? current) }

    func flip() {
        flipped.toggle()
        scheduleAutosave()
    }

    /// Fetches a node's legal moves (the board needs them to accept moves)
    /// and the threat its last move made, once per position.
    func inspect(_ id: Int) {
        let fen = tree[id].fen
        guard positions[fen] == nil else { return }
        let before = tree[id].parent.map { tree[$0].fen } ?? ""
        Task {
            if let info = try? await client.call("inspect", ["fen": fen, "before": before], as: PositionInfo.self) {
                positions[fen] = info
            }
        }
    }

    private func handle(event name: String, data: Data) {
        let decoder = JSONDecoder()
        switch name {
        case "analysis": if let a = try? decoder.decode(Analysis.self, from: data) { received(a) }
        case "reviewPosition": if let p = try? decoder.decode(ReviewPosition.self, from: data) { received(p) }
        case "reviewMove": if let m = try? decoder.decode(ReviewMove.self, from: data) { received(m) }
        case "reviewDone": if let d = try? decoder.decode(ReviewDone.self, from: data) { received(d) }
        case "reviewError": review.failed = true
        case "engineProgress": if let p = try? decoder.decode(EngineProgress.self, from: data) { received(p) }
        default: break
        }
    }
}

/// An arrow drawn by right-dragging from one square to another.
struct UserArrow: Hashable {
    let from: Int
    let to: Int
}
