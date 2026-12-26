import WholditKit
import Foundation

extension PlunkPose {
    /// Where each mood ends up. This is all that is shown with Reduce Motion.
    /// The scene mirrors Plunk when it looks and points, so its right hand is the one towards the stuck thing.
    static func rest(_ mood: Mood) -> PlunkPose {
        switch mood {
        case .idle: PlunkPose()
        case .eager: PlunkPose(tilt: 5, squash: -0.14, look: CGSize(width: 1, height: -2), eyes: 1.2, laugh: 0.8, brows: 1, left: CGPoint(x: -9, y: 62), right: CGPoint(x: 109, y: 62))
        case .looking: PlunkPose(tilt: 3, squash: 0.05, look: CGSize(width: 5, height: 0), eyes: 1.1, smile: 0.1, brows: 0.6, right: CGPoint(x: 114, y: 78), glass: 1, glassAngle: 66)
        case .found: PlunkPose(tilt: 5, look: CGSize(width: 5, height: 1), eyes: 1.08, laugh: 0.7, brows: 1, right: CGPoint(x: 105, y: 82), point: 1, pointAngle: -84)
        case .working: PlunkPose(squash: 0.05, smile: -0.1, strain: 1, brows: -0.5, left: CGPoint(x: 42, y: 27), right: CGPoint(x: 58, y: 36), shadow: 0)
        case .popped: PlunkPose(squash: -0.06, joy: 1, laugh: 1, left: CGPoint(x: -8, y: 58), right: CGPoint(x: 108, y: 58))
        case .sorry: PlunkPose(tilt: -7, squash: 0.1, look: CGSize(width: -1, height: 2), smile: -0.6, brows: -1, left: CGPoint(x: 40, y: 103), right: CGPoint(x: 60, y: 103))
        }
    }
}
