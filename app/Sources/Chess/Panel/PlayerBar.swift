import SwiftUI

/// A player above or below the board: an initial in a lavender circle, the
/// name and rating, and the clock as of the shown move.
struct PlayerBar: View {
    @Environment(AppState.self) private var state
    let white: Bool

    var body: some View {
        let name = white ? state.whiteName : state.blackName
        let elo = white ? state.whiteElo : state.blackElo
        HStack(spacing: 10) {
            Circle().fill(Theme.accentSoft)
                .overlay(Text(String(name.prefix(1)).uppercased()).font(.system(size: 14, weight: .bold)).italic()
                    .foregroundStyle(Color(hex: 0x37009E)))
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(name).font(Theme.ui(12.5, .medium)).foregroundStyle(Theme.text).lineLimit(1)
                    if let elo { Text(elo).font(Theme.ui(12)).foregroundStyle(Theme.dim) }
                }
                CapturedRow(captures: Captures(fen: state.fen), white: white)
            }
            Spacer()
            if state.puzzle == nil { ClockFace(white: white) }
        }
        .frame(height: 36)
    }
}

/// A side's clock, chess.com style: the side to move is lit white, the
/// other sits dark. It ticks while you're playing out a line on the board.
struct ClockFace: View {
    @Environment(AppState.self) private var state
    let white: Bool
    /// The menu bar's smaller board uses a smaller clock.
    var compact = false

    var body: some View {
        if state.isTiming {
            TimelineView(.periodic(from: .now, by: 0.1)) { context in face(at: context.date) }
        } else {
            face(at: .now)
        }
    }

    private func face(at now: Date) -> some View {
        let reading = state.clockReading(white: white, now: now)
        let active = state.position?.whiteToMove == white && state.position?.isOver != true
        let low = reading.countsDown && reading.seconds < 20
        return HStack(spacing: 6) {
            if active && state.isTiming {
                Image(systemName: "clock").font(.system(size: 11, weight: .semibold))
            }
            Text(Self.format(reading))
                .font(.system(size: compact ? 12.5 : 15, weight: .semibold, design: .rounded).monospacedDigit())
        }
        .foregroundStyle(active ? (low ? Color.white : Theme.chipText) : Theme.dim)
        .padding(.horizontal, compact ? 9 : 12).frame(minWidth: compact ? 70 : 92, alignment: .trailing).frame(height: compact ? 24 : 32)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(active ? (low ? Theme.fail : Theme.chip) : Theme.raised))
    }

    /// "4:59", "1:02:03", and tenths when a clock runs under 20 s ("0:12.4"), as chess.com shows them.
    static func format(_ reading: ClockReading) -> String {
        let seconds = reading.seconds, whole = Int(seconds)
        let h = whole / 3600, m = (whole % 3600) / 60, s = whole % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        if reading.countsDown, seconds < 20, seconds != seconds.rounded(.down) {
            return String(format: "%d:%02d.%d", m, s, Int(seconds * 10) % 10)
        }
        return String(format: "%d:%02d", m, s)
    }
}

/// The pieces a player has taken, small and overlapping within each kind,
/// then their material lead if they have one.
private struct CapturedRow: View {
    let captures: Captures
    let white: Bool
    private static let size: CGFloat = 17

    var body: some View {
        let taken = white ? captures.byWhite : captures.byBlack
        let lead = white ? captures.whiteLead : -captures.whiteLead
        HStack(spacing: 6) {
            if !taken.isEmpty {
                HStack(spacing: 3) {
                    ForEach(groups(taken), id: \.self) { group in
                        HStack(spacing: -Self.size * 0.62) {
                            ForEach(Array(group.enumerated()), id: \.offset) { _, code in
                                PieceImage(code: code).frame(width: Self.size, height: Self.size)
                            }
                        }
                    }
                }
                .padding(.horizontal, 4)
                .background(Capsule().fill(white ? Self.lightPill : Theme.raised))
            }
            if lead > 0 {
                Text("+\(lead)").font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(Theme.dim)
            }
        }
        .frame(height: Self.size + 2)
    }

    /// Black pieces vanish on the dark page; White's captures sit on a light pill.
    private static let lightPill = Color(hex: 0xD8DAFF)

    /// Runs of the same piece, kept in pawn-knight-bishop-rook-queen order.
    private func groups(_ codes: [String]) -> [[String]] {
        codes.reduce(into: [[String]]()) { out, code in
            if out.last?.first == code { out[out.count - 1].append(code) } else { out.append([code]) }
        }
    }
}
