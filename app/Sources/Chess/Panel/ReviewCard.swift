import SwiftUI

/// The game card, after the site's: who won and how, the eval graph, then
/// each side's accuracy and verdict tally once the review has run.
struct ReviewCard: View {
    @Environment(AppState.self) private var state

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
            if state.review.summary != nil {
                VStack(spacing: 8) {
                    TallyRow(white: true)
                    TallyRow(white: false)
                }
            }
            if state.review.failed {
                Text("The review stopped: the engine couldn't read this game.").font(Theme.ui(11.5)).foregroundStyle(Theme.fail)
            }
        }
        .card(padding: 12)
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

/// One side's accuracy and how many moves fell in each of the six buckets.
private struct TallyRow: View {
    @Environment(AppState.self) private var state
    let white: Bool

    var body: some View {
        let summary = state.review.summary
        let counts = summary?.counts[white ? "w" : "b"] ?? [:]
        let accuracy = white ? summary?.accuracy.w : summary?.accuracy.b
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(white ? state.whiteName : state.blackName)'s play").font(Theme.ui(11.5, .semibold)).foregroundStyle(Theme.text)
                Spacer()
                if let accuracy {
                    Text(String(format: "%.1f", accuracy)).font(.system(size: 11.5, weight: .bold).monospacedDigit()).foregroundStyle(Theme.text)
                    Text("accuracy").font(Theme.ui(10.5)).foregroundStyle(Theme.dim)
                }
            }
            HStack(spacing: 0) {
                ForEach(MoveClassStyle.tallyOrder, id: \.self) { c in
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
