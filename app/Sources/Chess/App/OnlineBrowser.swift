import Foundation

/// A chess site whose players' games can be listed: chess.com or Lichess.
enum OnlineSite: String {
    case chessCom, lichess

    var name: String { self == .chessCom ? "chess.com" : "Lichess" }
    /// chess-engine's method listing one page of a player's games.
    fileprivate var listMethod: String { self == .chessCom ? "chesscomGames" : "lichessGames" }
    /// Where the last username typed is kept (chess.com's key predates Lichess).
    var usernameKey: String { self == .chessCom ? "chesscomUser" : "lichessUser" }
    var linkHint: String { self == .chessCom ? "chess.com/game/live/123… or an event game" : "lichess.org/AbCd1234 or a broadcast game" }
    var olderLabel: String { self == .chessCom ? "Load older months" : "Load older games" }

    /// Whether text is a link to a game on this site.
    func isLink(_ text: String) -> Bool { text.contains(self == .chessCom ? "chess.com/" : "lichess.org/") }

    /// The site a pasted link belongs to, if any.
    static func of(link text: String) -> OnlineSite? {
        [.chessCom, .lichess].first { $0.isLink(text) }
    }
}

/// Browsing a player's games on one site, newest first; the fetching is done
/// by chess-engine against the site's public API.
@Observable
@MainActor
final class OnlineBrowser {
    let site: OnlineSite
    var username: String
    private(set) var games: [ChessComGame] = []
    private(set) var loading = false
    private(set) var error: String?
    private(set) var hasMore = false
    /// Whose games are listed: rows are drawn from their side of the board.
    private(set) var player = ""
    private var offset = 0

    private let client: EngineClient
    init(site: OnlineSite, client: EngineClient) {
        self.site = site
        self.client = client
        username = UserDefaults.standard.string(forKey: site.usernameKey) ?? ""
    }

    /// Whether the field holds a game link rather than a username.
    var isLink: Bool { site.isLink(username) }

    /// The link typed into the field, cleared of spaces.
    var link: String { username.trimmingCharacters(in: .whitespaces) }

    func fetch() {
        let name = username.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !isLink else { return }
        UserDefaults.standard.set(name, forKey: site.usernameKey)
        player = name.lowercased()
        games = []
        offset = 0
        loadPage()
    }

    func loadOlder() {
        offset += 1
        loadPage()
    }

    /// Shows an error from opening a link in this tab.
    func fail(_ message: String?) { error = message }
    func setLoading(_ on: Bool) { loading = on }

    private func loadPage() {
        loading = true
        error = nil
        let name = player, offset = offset
        Task {
            defer { loading = false }
            do {
                let page = try await client.call(site.listMethod, ["username": name, "offset": offset], as: ChessComMonth.self)
                guard name == player else { return }
                games += page.games
                hasMore = page.hasMore
                // A page with no standard games: keep going back, quietly.
                if page.games.isEmpty, page.hasMore { loadOlder() }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    /// Whether the listed player had the black pieces in this game.
    func playedBlack(_ game: ChessComGame) -> Bool {
        game.black.username.lowercased() == player
    }

    /// "win", "loss" or "draw" for the listed player.
    func outcome(_ game: ChessComGame) -> Outcome {
        let mine = playedBlack(game) ? game.black.result : game.white.result
        if mine == "win" { return .win }
        let drawn = ["agreed", "repetition", "stalemate", "insufficient", "50move", "timevsinsufficient"]
        return drawn.contains(mine) ? .draw : .loss
    }

    enum Outcome { case win, loss, draw }
}
