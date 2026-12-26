import Foundation
import Observation

/// What only the window knows: a drag over it, and whether Settings is showing.
@MainActor @Observable final class PanelState {
    var isOver = false
    var showsSettings = false
    /// How many rows a long list shows before it scrolls. The half row hints that there is more.
    private(set) var rowsShown = 4.5

    /// Keeps the last buttons on screen on small displays. Everything but the two lists needs about 450 points.
    func fit(screenHeight: CGFloat) { rowsShown = min(4.5, max(1.5, ((screenHeight - 450) / (2 * Theme.row) - 0.5).rounded(.down) + 0.5)) }
}
