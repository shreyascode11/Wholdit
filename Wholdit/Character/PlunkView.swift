import SwiftUI
import WholditKit

/// Plunk on stage. Decorative: hidden from VoiceOver, and nothing ever waits for the animation.
struct PlunkView: View {
    let mood: Mood
    var panel: PanelState?
    @ViewState private var pose: PlunkPose
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// For `--snapshots`, which has no time to wait.
    static var standsStill = false

    init(mood: Mood, panel: PanelState? = nil) {
        self.mood = mood
        self.panel = panel
        _pose = ViewState(initialValue: Self.standsStill ? Self.rest(mood) : Self.rest(.idle))
    }

    private var height: CGFloat { panel.map { Theme.plunk * $0.sceneHeight / Theme.scene.height } ?? Theme.plunk }

    var body: some View {
        Group {
            if reduceMotion || Self.standsStill {
                PlunkFigure(pose: Self.rest(mood)).id(mood).transition(.opacity)
            } else {
                PlunkFigure(pose: pose, gaze: mood == .idle ? panel?.gaze ?? .zero : .zero).animation(Theme.quick, value: panel?.gaze)
                    .task(id: Act(mood: mood, opened: panel?.opened ?? 0)) { await act() }
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : nil, value: mood)
        .scaleEffect(height / PlunkGrid.size.height)
        .frame(width: PlunkGrid.size.width * height / PlunkGrid.size.height, height: height)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// Opening the window again starts a new act, even in the same mood.
    private struct Act: Equatable { let mood: Mood, opened: Int }

    /// Where each mood ends up. This is all that is shown with Reduce Motion.
    static func rest(_ mood: Mood) -> PlunkPose {
        switch mood {
        case .idle: PlunkPose()
        case .eager: PlunkPose(tilt: 5, squash: -0.14, look: CGSize(width: 1, height: -2), eyes: 1.2, laugh: 0.8, brows: 1, left: CGPoint(x: -9, y: 62), right: CGPoint(x: 109, y: 62))
        case .looking: PlunkPose(squash: 0.1, look: CGSize(width: 2, height: 1), eyes: 1.1, smile: 0.1, brows: 0.6, right: CGPoint(x: 90, y: 104), glass: 1)
        case .found: PlunkPose(tilt: 5, look: CGSize(width: 2, height: 2), eyes: 1.08, laugh: 0.7, brows: 1, right: CGPoint(x: 106, y: 95), point: 1)
        case .working: PlunkPose(squash: 0.1, look: CGSize(width: 0, height: -1), smile: 0.1, brows: -0.5, left: CGPoint(x: 42, y: 27), right: CGPoint(x: 58, y: 36))
        case .popped: PlunkPose(squash: -0.06, joy: 1, laugh: 1, left: CGPoint(x: -8, y: 58), right: CGPoint(x: 108, y: 58))
        case .sorry: PlunkPose(tilt: -7, squash: 0.1, look: CGSize(width: -1, height: 2), smile: -0.6, brows: -1, left: CGPoint(x: 40, y: 103), right: CGPoint(x: 60, y: 103))
        }
    }

    private func act() async {
        let rest = Self.rest(mood)
        switch mood {
        case .looking:
            // Goes on for as long as the check does, and ends with it.
            var side = 3.0
            while !Task.isCancelled {
                guard await move(.easeInOut(duration: 0.4), 0.6, { $0 = rest; $0.look.width = side; $0.right.x = rest.right.x + side; $0.tilt = side }) else { return }
                side = -side
            }
        case .working:
            for _ in 0..<2 {
                guard await move(.easeOut(duration: 0.18), 0.2, { $0 = rest; $0.squash = 0.35; $0.lids = 0.3 }) else { return }
                guard await move(.spring(response: 0.3, dampingFraction: 0.5), 0.4, { $0.squash = -0.3; $0.lift = 4; $0.lids = 1 }) else { return }
            }
            _ = await move(.spring(response: 0.4, dampingFraction: 0.7), 0, { $0 = rest })
        case .popped:
            guard await move(.easeOut(duration: 0.12), 0.13, { $0 = PlunkPose(squash: 0.7, lids: 0.3, smile: 0.2) }) else { return }
            guard await move(.spring(response: 0.28, dampingFraction: 0.6), 0.22, { $0 = rest; $0.squash = -0.35; $0.lift = 14; $0.burst = 1 }) else { return }
            guard await move(.spring(response: 0.4, dampingFraction: 0.5), 0.25, { $0 = rest; $0.burst = 0.6 }) else { return }
            _ = await move(.easeOut(duration: 0.3), 0, { $0 = rest })
        case .idle:
            guard panel?.takeGreeting() == true else { _ = await move(.spring(response: 0.4, dampingFraction: 0.65), 0, { $0 = rest }); return }
            // One short wave when the window opens, then Plunk stands still.
            guard await move(.spring(response: 0.35, dampingFraction: 0.6), 0.25, { $0 = rest; $0.tilt = -4; $0.right = CGPoint(x: 110, y: 58); $0.laugh = 0.8 }) else { return }
            for x in [103.0, 113] { guard await move(.easeInOut(duration: 0.14), 0.15, { $0.right.x = x }) else { return } }
            guard await move(.spring(response: 0.4, dampingFraction: 0.7), 0.35, { $0 = rest }) else { return }
            guard await move(.easeOut(duration: 0.07), 0.09, { $0.lids = 0 }) else { return }
            _ = await move(.easeOut(duration: 0.1), 0, { $0.lids = 1 })
        case .eager, .found, .sorry:
            _ = await move(.spring(response: 0.4, dampingFraction: 0.65), 0, { $0 = rest })
        }
    }

    /// `false` when the mood changed meanwhile.
    private func move(_ animation: Animation, _ seconds: Double, _ change: (inout PlunkPose) -> Void) async -> Bool {
        withAnimation(animation) { change(&pose) }
        return (try? await Task.sleep(for: .seconds(seconds))) != nil && !Task.isCancelled
    }
}
