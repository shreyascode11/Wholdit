import SwiftUI
import WholditKit

/// Plunk on stage. Decorative: hidden from VoiceOver, and nothing ever waits for the animation.
struct PlunkView: View {
    let mood: Mood
    @ViewState private var pose: PlunkPose
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// For `--snapshots`, which has no time to wait.
    static var standsStill = false

    init(mood: Mood) {
        self.mood = mood
        _pose = ViewState(initialValue: Self.standsStill ? Self.rest(mood) : Self.rest(.idle))
    }

    var body: some View {
        Group {
            if reduceMotion || Self.standsStill {
                PlunkFigure(pose: Self.rest(mood)).id(mood).transition(.opacity)
            } else {
                PlunkFigure(pose: pose).task(id: mood) { await act() }
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : nil, value: mood)
        .scaleEffect(Theme.plunk / PlunkGrid.size.height)
        .frame(width: Theme.width - Theme.padding * 2, height: Theme.plunk)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// Where each mood ends up. This is all that is shown with Reduce Motion.
    static func rest(_ mood: Mood) -> PlunkPose {
        switch mood {
        case .idle: PlunkPose()
        case .eager: PlunkPose(tilt: 9, squash: -0.18, look: CGSize(width: 2, height: -3), eyes: 1.45, smile: 0.8)
        case .looking: PlunkPose(squash: 0.35, look: CGSize(width: 4, height: 1), eyes: 1.1, smile: 0.1)
        case .found: PlunkPose(tilt: -122, lift: 27, look: CGSize(width: -8, height: 3), eyes: 1.1, smile: 0.35, faceTurn: 116)
        case .working: PlunkPose(squash: 0.15, look: CGSize(width: 0, height: 2), smile: 0.1)
        case .popped: PlunkPose(squash: -0.08, look: CGSize(width: 0, height: -1), eyes: 1.2, smile: 1.15)
        case .sorry: PlunkPose(tilt: -13, squash: 0.12, look: CGSize(width: -1, height: 3), eyes: 0.9, smile: -0.7)
        }
    }

    private func act() async {
        let rest = Self.rest(mood)
        switch mood {
        case .looking:
            // Goes on for as long as the check does, and ends with it.
            var side = 4.0
            while !Task.isCancelled {
                guard await move(.easeInOut(duration: 0.35), 0.5, { $0 = rest; $0.look.width = side }) else { return }
                guard await move(.easeInOut(duration: 0.3), 0.35, { $0.squash = 0.12 }) else { return }
                side = -side
            }
        case .working:
            for _ in 0..<2 {
                guard await move(.easeOut(duration: 0.18), 0.2, { $0 = rest; $0.squash = 0.4 }) else { return }
                guard await move(.spring(response: 0.3, dampingFraction: 0.5), 0.4, { $0.squash = -0.35; $0.lift = 4 }) else { return }
            }
            _ = await move(.spring(response: 0.4, dampingFraction: 0.7), 0, { $0 = rest })
        case .popped:
            guard await move(.easeOut(duration: 0.12), 0.13, { $0 = PlunkPose(squash: 0.75, eyes: 0.6, smile: 0.2) }) else { return }
            guard await move(.spring(response: 0.28, dampingFraction: 0.6), 0.2, { $0 = PlunkPose(squash: -0.4, lift: 16, eyes: 1.4, smile: 1.25, burst: 1) }) else { return }
            guard await move(.spring(response: 0.4, dampingFraction: 0.5), 0.25, { $0 = rest; $0.burst = 0.6 }) else { return }
            _ = await move(.easeOut(duration: 0.3), 0, { $0 = rest })
        case .idle, .eager, .found, .sorry:
            _ = await move(.spring(response: 0.4, dampingFraction: 0.65), 0, { $0 = rest })
        }
    }

    /// `false` when the mood changed meanwhile.
    private func move(_ animation: Animation, _ seconds: Double, _ change: (inout PlunkPose) -> Void) async -> Bool {
        withAnimation(animation) { change(&pose) }
        return (try? await Task.sleep(for: .seconds(seconds))) != nil && !Task.isCancelled
    }
}
