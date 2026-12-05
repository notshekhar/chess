import Foundation

/// Where a piece may be premoved, by lichess.org's rule: only to a square
/// the move could become legal on after one move by the opponent. A line
/// blocked by two pieces, by your own piece, or by an enemy pawn that can't
/// step out of it is out; a capture of your own piece only counts if the
/// opponent can take it first (then you take back). Ported from lila's
/// ui/round/src/premove.ts (standard chess, no castling onto the rook).
///
/// Squares are 0–63, a1 = 0; x is the file, y the rank.
struct PremoveRules {
    /// The board the premove starts from (with earlier premoves made).
    let board: [Int: String]
    /// The side premoving.
    let white: Bool
    /// The move before this one: what decides whether en passant can happen.
    let lastMove: (from: Int, to: Int)?

    func targets(from square: Int) -> [Int] {
        guard let code = board[square], isFriend(square), let role = code.last else { return [] }
        return (0..<64).filter { $0 != square && allows(role, from: square, to: $0) }
    }

    private func allows(_ role: Character, from: Int, to: Int) -> Bool {
        switch role {
        case "P": pawn(from, to)
        case "N": Self.knightDir(from, to) && pathClear(from, to, pawnAdvance: false)
        case "B": Self.bishopDir(from, to) && pathClear(from, to, pawnAdvance: false)
        case "R": Self.rookDir(from, to) && pathClear(from, to, pawnAdvance: false)
        case "Q": (Self.rookDir(from, to) || Self.bishopDir(from, to)) && pathClear(from, to, pawnAdvance: false)
        case "K": king(from, to)
        default: false
        }
    }

    // MARK: Pieces

    private func pawn(_ from: Int, _ to: Int) -> Bool {
        let step = white ? 1 : -1
        let dx = abs(x(from) - x(to))
        if dx > 1 { return false }
        if dx == 0 { return Self.pawnAdvances(from, to, white: white) && pathClear(from, to, pawnAdvance: true) }
        if y(to) != y(from) + step { return false }
        if isEnemy(to) { return true }
        if isFriend(to) { return controlledByEnemy(to) }
        return someEnemyPawnCanAdvance(to)
            || enPassantVictim(square(x(to), y(to) + step))
            || controlledByEnemy(to, ignoringPawns: true)
    }

    private func king(_ from: Int, _ to: Int) -> Bool {
        if Self.kingDir(from, to), !isFriend(to) || enPassantVictim(to) || controlledByEnemy(to) { return true }
        return castles(from, to)
    }

    /// From the king's home square to c or g, with a rook in that corner and
    /// nothing but rooks between the king and the corner.
    private func castles(_ from: Int, _ to: Int) -> Bool {
        let home = white ? 0 : 7
        guard y(from) == home, y(to) == home, x(from) == 4 else { return false }
        let rook = (white ? "w" : "b") + "R"
        let rookFiles = (0..<8).filter { board[home * 8 + $0] == rook }
        guard (x(to) == 2 && rookFiles.contains(0)) || (x(to) == 6 && rookFiles.contains(7)) else { return false }
        return between(x(from), y(from), x(to) > x(from) ? 7 : 1, home).allSatisfy { board[$0] == nil || board[$0] == rook }
    }

    // MARK: The way there

    /// Whether one opponent move could clear the way: at most one piece of
    /// each side in between, and an enemy pawn in the way must be able to leave it.
    private func pathClear(_ from: Int, _ to: Int, pawnAdvance: Bool) -> Bool {
        var squares = between(from, to)
        if pawnAdvance { squares.append(to) }
        let friends = squares.filter(isFriend), enemies = squares.filter(isEnemy)
        if friends.count > 1 || enemies.count > 1 { return false }
        if let blocker = enemies.first, board[blocker]?.last == "P", !pawnCanLeave(blocker, path: Set(squares + [from])) {
            return false
        }
        // With an enemy in the way, the opponent's one move has to be that piece.
        let movers = enemies.first.map { Set([$0]) }
        if !pawnAdvance && isFriend(to) {
            return friends.isEmpty
                && (controlledByEnemy(to, only: movers) || enPassantVictim(to, only: movers, forbidden: squares))
        }
        return friends.isEmpty || enPassantVictim(friends[0], only: movers, forbidden: squares)
    }

    /// Whether an enemy pawn standing in the way has a move off the path.
    private func pawnCanLeave(_ pawn: Int, path: Set<Int>) -> Bool {
        let enemyStep = white ? -1 : 1
        guard let ahead = shifted(pawn, enemyStep) else { return false }
        let captures = adjacent(ahead).filter { enemyPawnCaptures(from: pawn, on: $0) }
        let pushes = [ahead, shifted(ahead, enemyStep)].compactMap { $0 }.filter { enemyPawnAdvances(from: pawn, to: $0) }
        return !(captures + pushes).allSatisfy(path.contains)
    }

    // MARK: What the opponent can do

    private func controlledByEnemy(_ target: Int, ignoringPawns: Bool = false, only: Set<Int>? = nil) -> Bool {
        enemySquares(only).contains { square in
            guard let role = board[square]?.last, !(ignoringPawns && role == "P") else { return false }
            let attacks = switch role {
            case "P": Self.pawnCaptures(square, target, white: !white)
            case "N": Self.knightDir(square, target)
            case "B": Self.bishopDir(square, target)
            case "R": Self.rookDir(square, target)
            case "Q": Self.rookDir(square, target) || Self.bishopDir(square, target)
            case "K": Self.kingDir(square, target)
            default: false
            }
            return attacks && (!"BRQ".contains(role) || between(square, target).allSatisfy { board[$0] == nil })
        }
    }

    private func someEnemyPawnCanAdvance(_ target: Int) -> Bool {
        enemySquares(nil).contains { enemyPawnAdvances(from: $0, to: target) }
    }

    private func enemyPawnAdvances(from pawn: Int, to target: Int) -> Bool {
        guard board[pawn] == (white ? "b" : "w") + "P" else { return false }
        let step = white ? -1 : 1
        return Self.pawnAdvances(pawn, target, white: !white)
            && between(x(pawn), y(pawn), x(target), y(target) + step).allSatisfy { board[$0] == nil }
    }

    private func enemyPawnCaptures(from pawn: Int, on target: Int) -> Bool {
        guard board[pawn] == (white ? "b" : "w") + "P", Self.pawnCaptures(pawn, target, white: !white) else { return false }
        return isFriend(target) || enPassantVictim(shifted(target, white ? 1 : -1))
    }

    /// Whether your pawn on `square` could vanish to an en passant capture:
    /// it just made a double step, with an enemy pawn beside it.
    private func enPassantVictim(_ square: Int?, only: Set<Int>? = nil, forbidden: [Int] = []) -> Bool {
        guard let square else { return false }
        if let lastMove, square != lastMove.to { return false }
        guard board[square] == (white ? "w" : "b") + "P", y(square) == (white ? 3 : 4) else { return false }
        if let lastMove, abs(y(lastMove.from) - y(square)) != 2 { return false }
        let pawns = enemySquares(only).filter { board[$0]?.last == "P" }
        let beside = [-1, 1].contains { delta in
            (0..<8).contains(x(square) + delta) && pawns.contains(square + delta)
        }
        return beside && !(shifted(square, white ? -1 : 1).map(forbidden.contains) ?? false)
    }

    // MARK: Board helpers

    private func isFriend(_ square: Int) -> Bool { board[square]?.hasPrefix(white ? "w" : "b") == true }
    private func isEnemy(_ square: Int) -> Bool { board[square]?.hasPrefix(white ? "b" : "w") == true }
    private func enemySquares(_ only: Set<Int>?) -> [Int] { (only.map(Array.init) ?? Array(board.keys)).filter(isEnemy) }

    private func x(_ square: Int) -> Int { square % 8 }
    private func y(_ square: Int) -> Int { square / 8 }

    private func square(_ x: Int, _ y: Int) -> Int? {
        (0..<8).contains(x) && (0..<8).contains(y) ? y * 8 + x : nil
    }

    private func shifted(_ square: Int, _ dy: Int) -> Int? { self.square(x(square), y(square) + dy) }

    private func adjacent(_ square: Int) -> [Int] {
        [self.square(x(square) - 1, y(square)), self.square(x(square) + 1, y(square))].compactMap { $0 }
    }

    private func between(_ a: Int, _ b: Int) -> [Int] { between(x(a), y(a), x(b), y(b)) }

    /// The squares strictly between two points on a line; none if they're not on one.
    private func between(_ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int) -> [Int] {
        let dx = x2 - x1, dy = y2 - y1
        if dx != 0, dy != 0, abs(dx) != abs(dy) { return [] }
        let sx = dx.signum(), sy = dy.signum()
        var out: [Int] = []
        var cx = x1 + sx, cy = y1 + sy
        while cx != x2 || cy != y2 {
            if let s = square(cx, cy) { out.append(s) }
            cx += sx
            cy += sy
        }
        return out
    }

    // MARK: Shapes of moves

    private static func knightDir(_ a: Int, _ b: Int) -> Bool { abs(a % 8 - b % 8) * abs(a / 8 - b / 8) == 2 }
    private static func rookDir(_ a: Int, _ b: Int) -> Bool { (a % 8 == b % 8) != (a / 8 == b / 8) }
    private static func bishopDir(_ a: Int, _ b: Int) -> Bool { abs(a % 8 - b % 8) == abs(a / 8 - b / 8) && a % 8 != b % 8 }
    private static func kingDir(_ a: Int, _ b: Int) -> Bool { max(abs(a % 8 - b % 8), abs(a / 8 - b / 8)) == 1 }

    private static func pawnCaptures(_ a: Int, _ b: Int, white: Bool) -> Bool {
        abs(a % 8 - b % 8) == 1 && b / 8 == a / 8 + (white ? 1 : -1)
    }

    /// One step forward, or two from the first two ranks.
    private static func pawnAdvances(_ a: Int, _ b: Int, white: Bool) -> Bool {
        let step = white ? 1 : -1, y1 = a / 8, y2 = b / 8
        return a % 8 == b % 8 && (y2 == y1 + step || (y2 == y1 + 2 * step && (white ? y1 <= 1 : y1 >= 6)))
    }
}
