package chess

import "fmt"

// SAN (standard algebraic notation) parsing and rendering.
//
// Parsing works by decoding the notation into a filter — piece type, optional
// origin file/rank hint, destination, promotion — and then matching it against
// the legal moves. That costs one move generation per ply, which is the same
// cost the caller pays to advance the game anyway.

var sanPieces = map[byte]Piece{
	'N': Knight, 'B': Bishop, 'R': Rook, 'Q': Queen, 'K': King,
}

// ParseSAN resolves a SAN move in this position. Check, mate and annotation
// suffixes (+ # ! ? and their doubled forms) are accepted and ignored.
func (p *Position) ParseSAN(san string) (Move, error) {
	var l MoveList
	p.GenerateLegal(&l)
	return p.ParseSANIn(san, &l)
}

// ParseSANIn is ParseSAN against a move list the caller has already generated.
// Replaying a game needs the legal moves anyway, and generating them twice per
// ply is the single most expensive thing the indexer could do to itself.
func (p *Position) ParseSANIn(san string, l *MoveList) (Move, error) {
	s := trimSANSuffix(san)
	if s == "" {
		return NoMove, fmt.Errorf("chess: empty SAN")
	}

	// Castling. Some sources write zeros instead of letter O.
	if s == "O-O" || s == "0-0" {
		return findCastle(l, 6)
	}
	if s == "O-O-O" || s == "0-0-0" {
		return findCastle(l, 2)
	}

	piece := Pawn
	i := 0
	if pc, ok := sanPieces[s[0]]; ok {
		piece = pc
		i = 1
	}

	// Promotion suffix, e.g. "=Q". Also accept the bare "e8Q" some tools emit.
	promo := NoPiece
	if n := len(s); n >= 2 {
		if s[n-2] == '=' {
			pc, ok := sanPieces[s[n-1]]
			if !ok {
				return NoMove, fmt.Errorf("chess: bad promotion in %q", san)
			}
			promo = pc
			s = s[:n-2]
		} else if pc, ok := sanPieces[s[n-1]]; ok && piece == Pawn && n >= 3 {
			promo = pc
			s = s[:n-1]
		}
	}

	// The destination is the last two characters; everything between the piece
	// letter and it is the disambiguator, possibly with an 'x' for a capture.
	if len(s) < i+2 {
		return NoMove, fmt.Errorf("chess: SAN %q is too short", san)
	}
	to, ok := ParseSquare(s[len(s)-2:])
	if !ok {
		return NoMove, fmt.Errorf("chess: bad destination in %q", san)
	}

	hint := s[i : len(s)-2]
	fromFile, fromRank := -1, -1
	for j := 0; j < len(hint); j++ {
		switch ch := hint[j]; {
		case ch == 'x' || ch == ':' || ch == '-':
			// capture or separator marks, no positional information
		case ch >= 'a' && ch <= 'h':
			fromFile = int(ch - 'a')
		case ch >= '1' && ch <= '8':
			fromRank = int(ch - '1')
		default:
			return NoMove, fmt.Errorf("chess: bad disambiguator %q in %q", ch, san)
		}
	}

	var match Move
	found := 0
	for _, m := range l.Moves() {
		if m.To() != to {
			continue
		}
		if m.Promotion() != promo {
			continue
		}
		from := m.From()
		if Piece(p.board[from]%6) != piece {
			continue
		}
		if fromFile >= 0 && from.File() != fromFile {
			continue
		}
		if fromRank >= 0 && from.Rank() != fromRank {
			continue
		}
		// A king move to g1/c1 is castling only if encoded as such; the plain
		// two-square king move does not exist, so no extra filtering is needed.
		match = m
		found++
	}

	switch found {
	case 1:
		return match, nil
	case 0:
		return NoMove, fmt.Errorf("chess: no legal move matches %q in %s", san, p.FEN())
	default:
		return NoMove, fmt.Errorf("chess: %q is ambiguous in %s", san, p.FEN())
	}
}

func findCastle(l *MoveList, toFile int) (Move, error) {
	for _, m := range l.Moves() {
		if m.IsCastle() && m.To().File() == toFile {
			return m, nil
		}
	}
	return NoMove, fmt.Errorf("chess: castling is not legal here")
}

// trimSANSuffix removes check, mate and commentary marks from the end of a move.
func trimSANSuffix(s string) string {
	for len(s) > 0 {
		switch s[len(s)-1] {
		case '+', '#', '!', '?':
			s = s[:len(s)-1]
		default:
			return s
		}
	}
	return s
}

// SAN renders m in standard algebraic notation, including the disambiguation
// the position requires and a trailing + or # when the move gives check.
func (p *Position) SAN(m Move) string {
	if m.IsCastle() {
		s := "O-O"
		if m.To().File() == 2 {
			s = "O-O-O"
		}
		return s + p.checkSuffix(m)
	}

	from, to := m.From(), m.To()
	piece := Piece(p.board[from] % 6)
	_, _, isCapture := p.PieceAt(to)
	if m.IsEnPassant() {
		isCapture = true
	}

	var out []byte
	if piece == Pawn {
		if isCapture {
			out = append(out, byte('a'+from.File()), 'x')
		}
	} else {
		out = append(out, pieceUpper[piece])
		out = append(out, p.disambiguate(m, piece, to)...)
		if isCapture {
			out = append(out, 'x')
		}
	}

	out = append(out, byte('a'+to.File()), byte('1'+to.Rank()))
	if pr := m.Promotion(); pr != NoPiece {
		out = append(out, '=', pieceUpper[pr])
	}
	return string(out) + p.checkSuffix(m)
}

// disambiguate returns the shortest origin hint that identifies the move:
// nothing if it is already unique, else the file, else the rank, else both.
func (p *Position) disambiguate(m Move, piece Piece, to Square) []byte {
	var l MoveList
	p.GenerateLegal(&l)

	var rivals []Square
	for _, c := range l.Moves() {
		if c == m || c.To() != to {
			continue
		}
		if Piece(p.board[c.From()]%6) == piece {
			rivals = append(rivals, c.From())
		}
	}
	if len(rivals) == 0 {
		return nil
	}

	from := m.From()
	sameFile, sameRank := false, false
	for _, r := range rivals {
		if r.File() == from.File() {
			sameFile = true
		}
		if r.Rank() == from.Rank() {
			sameRank = true
		}
	}
	switch {
	case !sameFile:
		return []byte{byte('a' + from.File())}
	case !sameRank:
		return []byte{byte('1' + from.Rank())}
	default:
		return []byte{byte('a' + from.File()), byte('1' + from.Rank())}
	}
}

func (p *Position) checkSuffix(m Move) string {
	next := p.MakeMove(m)
	if !next.InCheck() {
		return ""
	}
	var l MoveList
	next.GenerateLegal(&l)
	if l.n == 0 {
		return "#"
	}
	return "+"
}

// ParseUCI resolves a move in UCI long algebraic form ("e2e4", "e7e8q").
// Castling may be given either as the king's two-square move or, for
// compatibility with engines in Chess960 mode, as king-takes-own-rook.
func (p *Position) ParseUCI(uci string) (Move, error) {
	if len(uci) < 4 || len(uci) > 5 {
		return NoMove, fmt.Errorf("chess: bad UCI move %q", uci)
	}
	from, ok1 := ParseSquare(uci[0:2])
	to, ok2 := ParseSquare(uci[2:4])
	if !ok1 || !ok2 {
		return NoMove, fmt.Errorf("chess: bad UCI square in %q", uci)
	}
	promo := NoPiece
	if len(uci) == 5 {
		pc, ok := sanPieces[uci[4]-32] // lower case to upper
		if !ok {
			return NoMove, fmt.Errorf("chess: bad promotion in %q", uci)
		}
		promo = pc
	}

	var l MoveList
	p.GenerateLegal(&l)
	for _, m := range l.Moves() {
		if m.From() == from && m.Promotion() == promo {
			if m.To() == to {
				return m, nil
			}
			// King-takes-rook spelling of castling.
			if m.IsCastle() {
				rookFrom, _ := castleRookSquares(m.To())
				if to == rookFrom {
					return m, nil
				}
			}
		}
	}
	return NoMove, fmt.Errorf("chess: %q is not legal in %s", uci, p.FEN())
}
