import SwiftUI

/// Opening a game from a link (chess.com games and event games, Lichess games
/// and broadcasts), and following one that is still being played: new moves
/// are added to the game as they come, while you analyse anywhere in it.
extension AppState {
    /// How often a live game is asked for its new moves.
    static let livePollInterval: Duration = .seconds(5)
    /// A live game's review is redone at most this often, and once at the end.
    static let liveReviewEvery: TimeInterval = 60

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
                    follow(link)
                }
            } catch {
                if let browser { browser.fail(error.localizedDescription) } else { notice = error.localizedDescription }
            }
        }
    }

    func stopFollowing() { following = nil }

    /// Polls the link while the game is live and this game is still on the board.
    private func follow(_ link: String) {
        let live = LiveFollow(link: link)
        following = live
        Task {
            while following == live {
                try? await Task.sleep(for: Self.livePollInterval)
                guard following == live else { return }
                guard let fetched = try? await client.call("gameByLink", ["url": link], as: FetchedGame.self),
                      let game = try? await client.call("load", ["text": fetched.pgn], as: LoadedGame.self),
                      following == live else { continue }
                merge(game)
                if !fetched.live { finishFollowing(game) }
            }
        }
    }

    /// Adds the moves the board hasn't seen to the end of the game. If you
    /// were on the last move you're carried along; anywhere else you stay put.
    private func merge(_ game: LoadedGame) {
        let line = tree.mainline
        guard game.plies.count > line.count,
              zip(line, game.plies).allSatisfy({ tree[$0.0].ply?.uci == $0.1.uci }) else { return }
        let wasAtEnd = current == (line.last ?? GameTree.root)
        var tip = line.last ?? GameTree.root
        for ply in game.plies[line.count...] { tip = tree.add(ply, after: tip) }
        if wasAtEnd { go(to: tip) }
        if let started = following?.reviewedAt, Date().timeIntervalSince(started) >= Self.liveReviewEvery {
            following?.reviewedAt = Date()
            startReview()
        }
    }

    /// The game ended: take its result and review it in full.
    private func finishFollowing(_ game: LoadedGame) {
        following = nil
        result = game.result
        tags = game.tags
        startReview()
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
    var reviewedAt = Date()

    static func == (a: LiveFollow, b: LiveFollow) -> Bool { a.id == b.id }
}
