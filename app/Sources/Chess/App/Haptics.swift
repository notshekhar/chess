import AppKit

/// The trackpad's buzz for a checkmate or a win: a short burst of Force
/// Touch pulses, strong then spreading out, so it rumbles like the wave
/// rather than a single tap. macOS plays haptics only while a finger rests
/// on a Force Touch trackpad; otherwise this does nothing.
@MainActor
enum Haptics {
    /// When each pulse fires, in seconds from the first.
    static let pulses: [Double] = [0, 0.06, 0.12, 0.2, 0.32]

    static func rumble(after delay: TimeInterval) {
        let performer = NSHapticFeedbackManager.defaultPerformer
        for at in pulses {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + at) {
                performer.perform(.levelChange, performanceTime: .now)
            }
        }
    }
}
