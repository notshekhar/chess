import SwiftUI

/// A celebrated move's flight, after taketaketake.com's board: a brilliant
/// move "slams" (the piece lifts, grows, hangs, then drops and squashes), and
/// a great move "spins" one full turn on its way (the site's medal flip).
/// The curves and timings are the site's own.
struct HeroMove: Equatable {
    enum Style { case slam, spin }

    let pieceID: Int
    let from: Int
    let to: Int
    let style: Style
    let start: Date

    /// When a slam touches down: the landing sound and the wave.
    static let slamLanding: TimeInterval = 0.62

    var duration: TimeInterval { style == .slam ? 0.9 : 1.0 }
    var landing: TimeInterval { style == .slam ? Self.slamLanding : 0.82 }

    /// Where the piece is `elapsed` seconds in.
    struct Pose {
        var travel: CGFloat = 1   // 0 at `from`, 1 at `to`
        var lift: CGFloat = 0     // squares above the board
        var scale: CGFloat = 1
        var rotation: Double = 0  // radians, in the board's plane
    }

    func pose(at elapsed: TimeInterval) -> Pose {
        style == .slam ? slam(elapsed) : spin(elapsed)
    }

    /// Squares between the two centres.
    private var distance: CGFloat {
        let df = CGFloat(to % 8 - from % 8), dr = CGFloat(to / 8 - from / 8)
        return (df * df + dr * dr).squareRoot()
    }

    // Slam phases, as fractions of the 620 ms flight: grow, lift and travel 92%, hang, drop.
    private static let grow = 180.0 / 620, rise = 440.0 / 620, hang = 540.0 / 620
    private static let travelAtHang: CGFloat = 0.92, grown: CGFloat = 1.05, peak: CGFloat = 1.13, squash: CGFloat = 0.12

    private func slam(_ t: TimeInterval) -> Pose {
        let n = min(max(t / landing, 0), 1)
        let height = min(max(distance * 0.45, 0.9), 1.35)
        if t >= landing {
            let after = min((t - landing) / (duration - landing), 1)
            return Pose(scale: 1 - Self.squash * CGFloat(sin(.pi * after)))
        }
        let cubicOut = { (x: Double) in CGFloat(1 - pow(1 - x, 3)) }
        switch n {
        case ..<Self.grow:
            return Pose(travel: 0, scale: 1 + (Self.grown - 1) * cubicOut(n / Self.grow))
        case ..<Self.rise:
            let e = cubicOut((n - Self.grow) / (Self.rise - Self.grow))
            return Pose(travel: Self.travelAtHang * e, lift: height * e, scale: Self.grown + (Self.peak - Self.grown) * e)
        case ..<Self.hang:
            return Pose(travel: Self.travelAtHang, lift: height, scale: Self.peak)
        default:
            let i = CGFloat(pow((n - Self.hang) / (1 - Self.hang), 3))
            return Pose(travel: Self.travelAtHang + (1 - Self.travelAtHang) * i, lift: height * (1 - i), scale: Self.peak + (1 - Self.peak) * i)
        }
    }

    /// One full turn while travelling, a gentle hop, then a small wobble.
    private func spin(_ t: TimeInterval) -> Pose {
        let n = min(max(t / landing, 0), 1)
        let eased = n < 0.5 ? 4 * n * n * n : 1 - pow(-2 * n + 2, 3) / 2
        let direction: Double = to % 8 >= from % 8 ? -1 : 1
        if t >= landing {
            let r = min((t - landing) / (duration - landing), 1)
            return Pose(rotation: direction * 0.12 * sin(2 * .pi * r) * (1 - r))
        }
        return Pose(travel: CGFloat(eased), lift: 0.4 * CGFloat(sin(.pi * n)),
                    scale: 1 + 0.14 * CGFloat(sin(.pi * eased)), rotation: direction * 2 * .pi * eased)
    }
}
