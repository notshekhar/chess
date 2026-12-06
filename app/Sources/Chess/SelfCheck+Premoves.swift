import Foundation

/// lichess.org's own premove tests (lila ui/round/tests/premove.test.ts,
/// the standard-chess ones), each also checked mirrored top to bottom and,
/// where lila does, rotated half a turn with the colours swapped.
extension SelfCheck {
    private struct PremoveCase {
        let name: String
        let fen: String
        /// The side to move; the other side premoves.
        let turnWhite: Bool
        let lastMove: (String, String)?
        let expected: [String: [String]]
        var mirrored = true
        var rotated = true
    }

    static func premovesFollowLichess() {
        let cases = [
            PremoveCase(name: "trimmed", fen: "krn1Br1B/2bP2p1/3r2Rp/Ppq1pPr1/qP4n1/p3r1P1/PbnP2KP/R4r1q w - - 0 1",
                        turnWhite: true, lastMove: ("e7", "e5"), expected: [
                "f8": ["g8", "h8", "e8", "d8", "f7", "f6", "f5", "f4", "f3", "f2"],
                "f1": ["h1", "g1", "e1", "d1", "c1", "b1", "a1", "f2", "f3", "f4", "f5", "f6", "f7"],
                "g5": ["h5", "f5", "e5", "d5", "g6", "g7"],
                "e3": ["g3", "f3", "d3", "c3", "b3", "e2", "e1", "e4", "e5", "e6"],
                "d6": ["e6", "f6", "g6", "h6", "c6", "b6", "a6", "d7", "d8", "d5", "d4", "d3", "d2", "d1"],
                "b8": ["c8", "b7", "b6"],
                "h1": ["h2", "h3", "h4", "g1", "f1", "g2", "f3", "e4", "d5", "c6", "b7"],
                "a4": ["b3", "b4", "c4", "d4", "e4", "f4", "a5", "a6"],
                "c5": ["c4", "c3", "d4", "e3", "d5", "e5", "f5", "d6", "c6", "b6", "a7", "b4"],
                "a8": ["b7", "a7"],
                "c8": ["e7", "d6", "b6", "a7"],
                "g4": ["h2", "h6", "f6", "e5", "e3", "f2"],
                "c2": ["e1", "e3", "d4", "b4", "a1"],
                "b2": ["c1", "a1", "c3", "d4", "e5", "f6"],
                "c7": ["d8", "d6", "b6", "a5"],
                "h6": ["h5", "g5"],
                "g7": ["h6", "g6", "f6"],
                "e5": ["e4", "d4"],
                "b5": ["b4"],
                "a3": [],
            ]),
            PremoveCase(name: "en passant with no last move", fen: "8/2k5/4p3/5RPp/1pP1pP2/3Pp2R/B6B/2R5 b - - 0 1",
                        turnWhite: false, lastMove: nil, expected: [
                "a2": ["b1", "b3", "c4", "d5", "e6"],
                "h2": ["g1", "g3", "f4", "e5", "d6", "c7"],
                "h3": ["g3", "f3", "e3", "h4", "h5"],
                "f5": ["e5", "d5", "c5", "b5", "a5", "f6", "f7", "f8", "f4", "f3"],
                "c1": ["a1", "b1", "d1", "e1", "f1", "g1", "h1", "c2", "c3"],
                "c4": ["c5"],
                "f4": ["e5"],
                "g5": ["g6"],
                "d3": ["d4", "e4"],
            ]),
            PremoveCase(name: "lila#18224", fen: "R7/6k1/8/8/5pp1/8/p4PK1/r7 b - - 0 56",
                        turnWhite: false, lastMove: ("h2", "g2"), expected: [
                "a8": ["a7", "a6", "a5", "a4", "a3", "a2", "b8", "c8", "d8", "e8", "f8", "g8", "h8"],
                "f2": ["f3", "g3"],
                "g2": ["h1", "g1", "f1", "h2", "h3", "g3", "f3"],
            ], rotated: false),
            PremoveCase(name: "promotion", fen: "n3r1RB/PkP1P1PP/8/8/8/8/8/2K5 b - - 0 1",
                        turnWhite: false, lastMove: nil, expected: [
                "c7": ["c8", "b8", "d8"], "e7": ["d8", "e8", "f8"], "g7": ["f8"],
                "g8": ["f8", "e8", "d8", "c8", "b8", "a8"], "h7": ["g8"], "a7": ["a8", "b8"],
                "c1": ["b1", "b2", "c2", "d2", "d1"],
            ]),
            // lila also lets the king drop on its rook to castle; here castling is to c1 or g1 only.
            PremoveCase(name: "king and rooks", fen: "4k3/8/8/8/8/8/8/R3K2R b - - 0 1",
                        turnWhite: false, lastMove: nil, expected: [
                "e1": ["d1", "d2", "e2", "f2", "f1", "c1", "g1"],
                "a1": ["a2", "a3", "a4", "a5", "a6", "a7", "a8", "b1", "c1", "d1"],
                "h1": ["h2", "h3", "h4", "h5", "h6", "h7", "h8", "g1", "f1"],
            ], rotated: false),
            PremoveCase(name: "castled kingside", fen: "4k3/8/8/8/8/8/8/R4RK1 b - - 0 1",
                        turnWhite: false, lastMove: nil, expected: [
                "g1": ["f2", "g2", "h2", "h1"],
                "f1": ["f2", "f3", "f4", "f5", "f6", "f7", "f8", "e1", "d1", "c1", "b1"],
                "a1": ["a2", "a3", "a4", "a5", "a6", "a7", "a8", "b1", "c1", "d1", "e1"],
            ], rotated: false),
            PremoveCase(name: "castled queenside", fen: "4k3/8/8/8/8/8/8/2KR3R b - - 0 1",
                        turnWhite: false, lastMove: nil, expected: [
                "c1": ["b1", "b2", "c2", "d2"],
                "d1": ["d2", "d3", "d4", "d5", "d6", "d7", "d8", "e1", "f1", "g1"],
                "h1": ["h2", "h3", "h4", "h5", "h6", "h7", "h8", "g1", "f1", "e1"],
            ], rotated: false),
        ]
        for test in cases {
            let board = placement(of: test.fen)
            let expected = Dictionary(uniqueKeysWithValues: test.expected.map { (Square.index($0), Set($1.map(Square.index))) })
            let last = test.lastMove.map { (from: Square.index($0.0), to: Square.index($0.1)) }
            checkPremoves(test.name, board: board, white: !test.turnWhite, lastMove: last, expected: expected)
            if test.mirrored {
                checkPremoves(test.name + " mirrored", transformed: { $0 % 8 + (7 - $0 / 8) * 8 },
                              board: board, white: !test.turnWhite, lastMove: last, expected: expected)
            }
            if test.rotated {
                checkPremoves(test.name + " rotated", transformed: { 63 - $0 },
                              board: board, white: !test.turnWhite, lastMove: last, expected: expected)
            }
        }
    }

    /// The same position with every square moved by `transformed` and the colours swapped.
    private static func checkPremoves(_ name: String, transformed move: (Int) -> Int, board: [Int: String], white: Bool,
                                      lastMove: (from: Int, to: Int)?, expected: [Int: Set<Int>]) {
        let swapped = Dictionary(uniqueKeysWithValues: board.map { (move($0), ($1.hasPrefix("w") ? "b" : "w") + $1.dropFirst()) })
        checkPremoves(name, board: swapped, white: !white, lastMove: lastMove.map { (move($0.from), move($0.to)) },
                      expected: Dictionary(uniqueKeysWithValues: expected.map { (move($0), Set($1.map(move))) }))
    }

    private static func checkPremoves(_ name: String, board: [Int: String], white: Bool,
                                      lastMove: (from: Int, to: Int)?, expected: [Int: Set<Int>]) {
        let rules = PremoveRules(board: board, white: white, lastMove: lastMove)
        for square in 0..<64 {
            let got = Set(rules.targets(from: square))
            let want = expected[square] ?? []
            guard got != want else { continue }
            let names = { (s: Set<Int>) in s.map(Square.name).sorted().joined(separator: " ") }
            check(false, "premoves (\(name)) from \(Square.name(square)): got [\(names(got))], lichess has [\(names(want))]")
        }
    }

    /// A dragged piece lands where it was let go, before the engine replies,
    /// and a cancelled promotion puts the pawn back.
    static func dropsLandAtOnce() {
        let state = AppState.shared
        let sq = Square.index
        let fen = "4k3/4P3/8/8/8/8/3P4/4K3 w - - 0 1"
        state.tree = GameTree(startFen: fen)
        state.current = GameTree.root
        state.positions[fen] = PositionInfo(fen: fen, turn: "w", legal: ["d2d4", "e7e8q", "e7e8n"], check: false, status: "", threat: nil)
        state.tracker = PieceTracker()
        state.tracker.update(to: placement(of: fen))
        state.attempt(from: sq("d2"), to: sq("d4"), dragged: true)
        check(state.tracker.pieces.contains { $0.square == sq("d4") && $0.code == "wP" }
              && !state.tracker.pieces.contains { $0.square == sq("d2") }, "a dropped piece stays where it was let go")
        state.tracker.update(to: placement(of: fen))
        state.attempt(from: sq("e7"), to: sq("e8"), dragged: true)
        check(state.promotion != nil && state.tracker.pieces.contains { $0.square == sq("e8") && $0.code == "wP" }, "a pawn dropped to promote waits on its square")
        state.cancelPromotion()
        check(state.tracker.pieces.contains { $0.square == sq("e7") && $0.code == "wP" },
              "cancelling the promotion puts the pawn back")
        state.positions[fen] = nil
        state.tree = GameTree(startFen: AppState.startFen)
        state.current = GameTree.root
        state.tracker = PieceTracker()
    }
}
