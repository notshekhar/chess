# How moves are rated

Every move in a reviewed game gets one rating. The rules follow
Chess.com's published ones: their help pages, plus what the open-source
reviewers (WintrChess, En Croissant, open-brilly-finder) learned from
their real badges. We copied ideas only; those projects are GPL-3.

The code: `internal/review/classify.go`, `sacrifice.go`, `blunder.go`
and `review.go`.

## The search

Stockfish searches every position of the game to **depth 18** and keeps
its **top two moves** (MultiPV 2). The second move is what tells a
"great" only-move apart from a merely best one.

## Expected points

Ratings are measured in **expected points**: your chance of winning on a
0–100 scale, worked out from the engine's eval. We use WintrChess's
approximation of Chess.com's curve:

```
expected points = 100 / (1 + e^(−0.0035 × eval in centipawns))
```

| Eval | Expected points |
|---|---|
| +0 | 50 |
| +3 | about 74 |
| +8 | about 94 |

A move's **loss** is how many expected points it gives away compared
with the engine's best move. The engine's own move always loses 0.

## The order

A move is checked top to bottom, and the first rule that fits wins.

### 1. Forced →

You had only one legal move.

### 2. The engine's #1 move

**Brilliant !!**: all of these must hold:

- **Real material goes.** After the move, one of your knights, bishops,
  rooks or queens can be taken and the opponent comes out at least
  **2 points** up on that square, counting the trades. It can be any
  piece on the board, not only the one that moved, but the offer must be
  new: a piece that was already hanging and is left there doesn't count.
- **You're not worse after it**: eval −0.30 or better for you.
- **You needed it**: the second-best move would have left you below
  **+7**. This doesn't apply when the move keeps a **forced mate**;
  Chess.com marks those sacrifices brilliant too.
- **It isn't a fake sacrifice**: you weren't in check, it isn't a
  promotion, and it isn't just moving a threatened piece to safety.

**Great !**: the second-best move would have lost **10 or more** expected
points: this was the only good move. It's never Great for an obvious
move:

- getting out of check,
- taking the piece that just moved,
- taking back material you just lost,
- grabbing a free piece.

**Best ★**: any other time you play the engine's #1 move.

### 3. Any other move: by expected points lost

| Lost | Rating |
|---|---|
| under 2 | Excellent |
| 2 to 5 | Good |
| 5 to 10 | Inaccuracy ?! |
| 10 to 20 | Mistake ? |
| 20 or more | Blunder ?? |

These are Chess.com's bands (0.02, 0.05, 0.10, 0.20) on a 0–100 scale.

**A Blunder must do real damage**, as on Chess.com since Game Review V2.
Otherwise it's a Mistake. It must either:

- walk into a forced mate, or
- leave you **a pawn or more** worse off in material than the best move,
  6 plies (3 moves each) down both engine lines.

**Miss ✕**: you didn't punish your opponent's mistake. All of these must
hold:

- your opponent's last move gave away **10 or more** expected points,
- you were at **70 or more** before your move,
- your move is a Mistake or a Blunder.

### 4. Book 📖 (optional)

Off by default. Turn it on in **Settings → Review → Show book moves**.

A move is Book when the position after it is one of Lichess's named
openings (`internal/opening`, about 3,900 of them, CC0). Every move is
rated by the rules above either way; theory only carries its opening's
name. So the switch changes what you see straight away, with no new
review. With it on, a book move shows the Book badge and "Opening
theory: Petrov's Defense (C42)".

## Accuracy

Each move's accuracy % uses Lichess's formula on Lichess's win-% curve,
so the numbers match what players see elsewhere. A side's accuracy is the
average over its moves.

## Where we differ from Chess.com

- **Rating leniency.** Chess.com goes easier on lower-rated players, but
  its formula isn't public. We rate everyone on the same curve.
- **Their engine.** Chess.com's engine sometimes picks a different best
  move than our Stockfish at depth 18. Brilliant and Great need the
  engine's #1 move, so those cases can differ.
- **Tricky.** It's on Chess.com's icon sheet but isn't a Game Review
  rating ("tricky to find" is how they describe Brilliant), so we left it
  out.

## Saved reviews

A saved review records which version of these rules made it. When the
rules change, an older review is redone the next time its game opens.
