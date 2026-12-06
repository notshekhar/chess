import SwiftUI

/// Opening a game from a link (chess.com games and event games, Lichess games
/// and broadcasts), and following one that is still being played: new moves
/// are added to the game as they come, while you analyse anywhere in it.
extension AppState {
    /// How often a live game is asked for its new moves: quick enough that a
    /// move shows within a few seconds, slow enough to be a polite API client.
    static let livePollInterval: Duration = .seconds(3)
    /// A broadcast's think time is in whole seconds, so its date for the last
    /// move wobbles by up to a second from poll to poll.
    static let clockSlack: TimeInterval = 1

    /// Opens a game link; a live one is followed until it ends.
    func openLink(_ link: String, from browser: OnlineBrowser? = nil) {
        browser?.setLoading(true)
        browser?.fail(nil)
        Task {
            defer { browser?.setLoading(false) }
            do {
                let fetched = try await client.call("gameByLink", ["url": link], as: FetchedGame.self)
                try await loadGame(fetched.pgn, fromBlack: userPlaysBlack(in: fetched, site: OnlineSite.of(link: link)))
                if fetched.live {
                    // A game being played is watched from its latest move.
                    last()
                    follow(link, lastMove: fetched.lastMoveDate)
                }
            } catch {
                if let browser { browser.fail(error.localizedDescription) } else { notice = error.localizedDescription }
            }
        }
    }

    func stopFollowing() { following = nil }

    /// Polls the link while the game is live and this game is still on the
    /// board; `checkNow` asks at once, for a game reopened after a while.
    func follow(_ link: String, lastMove: Date? = nil, checkNow: Bool = false) {
        var live = LiveFollow(link: link)
        live.lastMoveSeen = lastMove ?? Date()
        if tree.gameEnd == nil { tree.gameEnd = tree.mainline.last ?? GameTree.root }
        following = live
        Task {
            var wait = !checkNow
            while following == live {
                if wait { try? await Task.sleep(for: Self.livePollInterval) }
                wait = true
                guard following == live else { return }
                try? await checkLive(live)
            }
        }
    }

    /// The sync button: looks at the site now, saying so if it can't.
    func syncLiveNow() {
        guard let live = following, !liveSyncing else { return }
        liveSyncing = true
        Task {
            defer { liveSyncing = false }
            do { try await checkLive(live) } catch { notice = "Couldn't sync: \(error.localizedDescription)" }
        }
    }

    /// One look at the site for the game being followed.
    private func checkLive(_ live: LiveFollow) async throws {
        let (fetched, game) = try await fetchLive(live.link)
        guard following == live else { return }
        merge(game, lastMove: fetched.lastMoveDate)
        if !fetched.live { finishFollowing(game) }
    }

    /// A live game as the site has it now, read into moves.
    func fetchLive(_ link: String) async throws -> (FetchedGame, LoadedGame) {
        let fetched = try await client.call("gameByLink", ["url": link], as: FetchedGame.self)
        return (fetched, try await client.call("load", ["text": fetched.pgn], as: LoadedGame.self))
    }

    /// Brings in the game as the site has it. Its moves are walked down the
    /// tree as the game's own (first) moves, so what you tried on the board
    /// becomes variations and a site's correction or late clock wins. A new
    /// move takes the board to it wherever you were: following a game means
    /// seeing each move as it's played, and your lines stay in the tree.
    func merge(_ game: LoadedGame, lastMove: Date?) {
        var next = tree
        let tip = next.adoptGame(game.plies)
        let oldEnd = tree.gameEnd ?? tree.mainline.last ?? GameTree.root
        let oldLine = tree.mainline
        settleClock(lastMove: lastMove, newMove: tip != oldEnd)
        guard tip != oldEnd || next.timedMainline != tree.timedMainline else { return }
        tree = next
        if tip != oldEnd { go(to: tip) }
        noteUnseen(Self.plies(from: oldEnd, to: tip, in: tree.mainline, was: oldLine))
        if tree.mainline != oldLine { startReview(keepingResults: true) }
    }

    /// How many moves the game grew by: the new end's place on the mainline
    /// past the old one's (the root sits before the first move).
    private static func plies(from oldEnd: Int, to tip: Int, in line: [Int], was oldLine: [Int]) -> Int {
        let before = oldLine.firstIndex(of: oldEnd) ?? -1
        return max(0, (line.firstIndex(of: tip) ?? -1) - before)
    }

    /// The live clock runs from the site's time for the last move when it
    /// gives one (so it's right even on the first poll after reopening),
    /// else from when a new move reached us.
    private func settleClock(lastMove: Date?, newMove: Bool) {
        guard let seen = following?.lastMoveSeen else { return }
        let next = lastMove ?? (newMove ? Date() : seen)
        // Every poll re-dates it; only a real change is worth a save.
        if abs(next.timeIntervalSince(seen)) > Self.clockSlack { following?.lastMoveSeen = next }
    }

    /// The game ended: take its result and finish its review.
    private func finishFollowing(_ game: LoadedGame) {
        following = nil
        result = game.result
        tags = game.tags
        // Watching the end as it happens: a mate celebrated itself as it came
        // in; a draw, resignation or flag is only known now.
        if current == tree.gameEnd, let ply = lastMove { celebrateGameEnd(after: ply) }
        startReview(keepingResults: true)
    }

    /// Whether the user (the username last listed on that site) had black.
    private func userPlaysBlack(in game: FetchedGame, site: OnlineSite?) -> Bool? {
        guard let site, let you = UserDefaults.standard.string(forKey: site.usernameKey)?.lowercased(), !you.isEmpty else { return nil }
        if game.black.lowercased() == you { return true }
        return game.white.lowercased() == you ? false : nil
    }
}

/// A live game being followed. Each follow is its own value, so an old poll
/// loop stops the moment another game (or another follow) replaces it.
struct LiveFollow: Equatable {
    let id = UUID()
    let link: String
    /// When the game's latest move was played: the side to move's clock
    /// runs from here. Lichess says; for chess.com events it's when the move
    /// reached us, up to one poll late.
    var lastMoveSeen = Date()

    static func == (a: LiveFollow, b: LiveFollow) -> Bool { a.id == b.id }
}
