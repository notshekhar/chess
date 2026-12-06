import SwiftUI

/// The game card, after the site's: who won and how, the eval graph, then
/// each side's accuracy and verdict tally once the review has run. The
/// scores fold to one line, so the move list below keeps its room.
struct ReviewCard: View {
    @Environment(AppState.self) private var state
    @AppStorage("reviewScoresOpen") private var scoresOpen = false

    var body: some View {
        VStack(spacing: 12) {
            if let headline = state.headline {
                VStack(spacing: 2) {
                    Text(headline.title).font(Theme.ui(13.5, .semibold)).foregroundStyle(Theme.text)
                    if !headline.subtitle.isEmpty {
                        Text(headline.subtitle).font(Theme.ui(11.5)).foregroundStyle(Theme.dim)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            EvalGraph()
            if state.review.isRunning { progress }
            if let summary = state.review.summary {
                ScoreLine(summary: summary, open: $scoresOpen)
                if scoresOpen {
                    ScoreRow(summary: summary)
                    VStack(spacing: 8) {
                        TallyRow(white: true)
                        TallyRow(white: false)
                    }
                }
            }
            if state.review.failed {
                Text("The review stopped: the engine couldn't read this game.").font(Theme.ui(11.5)).foregroundStyle(Theme.fail)
            }
        }
        .card(padding: 12)
        .overlay(alignment: .topTrailing) { if !state.review.isRunning { reviewAgain } }
    }

    /// Runs the review again from scratch, say on a game saved before a
    /// better review existed; the new one is kept with the game.
    private var reviewAgain: some View {
        Button { state.startReview() } label: { Image(systemName: "arrow.clockwise") }
            .buttonStyle(IconButtonStyle())
            .help("Review again")
            .padding(6)
            .disabled(state.tree.mainline.isEmpty)
    }

    private var progress: some View {
        HStack(spacing: 8) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.well)
                    Capsule().fill(Theme.accent).frame(width: proxy.size.width * state.review.progress)
                }
            }
            .frame(height: 4)
            Text("Reviewing \(Int(state.review.progress * 100))%")
                .font(Theme.ui(10.5).monospacedDigit()).foregroundStyle(Theme.dim)
        }
    }
}

/// The scores folded: each side's accuracy and game rating on one line,
/// and the chevron that opens the tiles and tallies.
private struct ScoreLine: View {
    @Environment(AppState.self) private var state
    let summary: ReviewDone
    @Binding var open: Bool

    var body: some View {
        Button { withAnimation(Theme.snap) { open.toggle() } } label: {
            HStack(spacing: 10) {
                side(white: true, accuracy: summary.accuracy.w, rating: summary.rating?.w)
                side(white: false, accuracy: summary.accuracy.b, rating: summary.rating?.b)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.dim)
                    .rotationEffect(.degrees(open ? 180 : 0))
            }
            .padding(.horizontal, 10).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.well))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .help(open ? "Fold the scores" : "Show the accuracy tiles and move counts")
    }

    private func side(white: Bool, accuracy: Double, rating: Int?) -> some View {
        HStack(spacing: 6) {
            Circle().fill(white ? Theme.chip : Theme.raised).overlay(Circle().stroke(Theme.line)).frame(width: 9, height: 9)
            Text(String(format: "%.1f", accuracy)).font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.text)
            if let rating, rating > 0 {
                Text("≈\(String(rating))").font(Theme.ui(11).monospacedDigit()).foregroundStyle(Theme.dim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help("\(white ? state.whiteName : state.blackName): accuracy, and the rating the game's play looks like")
    }
}

/// Each side's accuracy and game rating, white's tile light and black's dark, as on chess.com.
private struct ScoreRow: View {
    @Environment(AppState.self) private var state
    let summary: ReviewDone

    var body: some View {
        HStack(spacing: 8) {
            tile(white: true, accuracy: summary.accuracy.w, rating: summary.rating?.w)
            tile(white: false, accuracy: summary.accuracy.b, rating: summary.rating?.b)
        }
    }

    private func tile(white: Bool, accuracy: Double, rating: Int?) -> some View {
        let ink = white ? Theme.chipText : Theme.text
        return VStack(spacing: 2) {
            Text(white ? state.whiteName : state.blackName).font(Theme.ui(11, .medium)).foregroundStyle(ink.opacity(0.7)).lineLimit(1)
            Text(String(format: "%.1f", accuracy)).font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(ink)
            Text("accuracy").font(Theme.ui(10)).foregroundStyle(ink.opacity(0.6))
            if let rating, rating > 0 {
                Text("≈\(String(rating)) game rating").font(Theme.ui(11, .semibold).monospacedDigit()).foregroundStyle(ink.opacity(0.85))
                    .padding(.top, 4)
                    .help("The rating this game's play looks like, from its accuracy and centipawn loss. Fitted on 92,517 rated lichess games; one game is usually off by about 200 either way.")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(white ? Theme.chip : Theme.well))
    }
}

/// How many of one side's moves fell in each of the six buckets.
private struct TallyRow: View {
    @Environment(AppState.self) private var state
    let white: Bool

    var body: some View {
        let summary = state.review.summary
        let side = white ? "w" : "b"
        let counts = (state.plainRatings ? summary?.plainCounts?[side] : summary?.counts[side]) ?? [:]
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(white ? state.whiteName : state.blackName)'s play").font(Theme.ui(11.5, .semibold)).foregroundStyle(Theme.text)
                Spacer()
            }
            HStack(spacing: 0) {
                ForEach(state.plainRatings ? MoveClassStyle.plainTallyOrder : MoveClassStyle.tallyOrder, id: \.self) { c in
                    VStack(spacing: 4) {
                        ClassBadge(moveClass: c, size: 18)
                        Text("\(count(c, in: counts))").font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(Theme.text)
                    }
                    .frame(maxWidth: .infinity)
                    .help(MoveClassStyle.of(c).label)
                }
            }
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.well))
        }
    }

    private func count(_ bucket: MoveClass, in counts: [String: Int]) -> Int {
        counts.filter { MoveClass(rawValue: $0.key).map(MoveClassStyle.bucket) == bucket }.values.reduce(0, +)
    }
}
