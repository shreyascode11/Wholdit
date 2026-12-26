import Foundation
import Observation

/// What only the window knows: a drag over it, and whether Settings is showing.
@MainActor @Observable final class PanelState {
    var isOver = false
    var showsSettings = false
    private var screenHeight: CGFloat = 1000

    func fit(screenHeight: CGFloat) { self.screenHeight = screenHeight }
    /// How many rows a long list shows before it scrolls, so that the last buttons stay on small displays.
    /// The half row hints that there is more. Everything but the drives and ports needs up to 560 points, and 700 with the ports unfolded.
    func rowsShown(portsOpen: Bool) -> Double {
        let rows = (screenHeight - (portsOpen ? 700 : 560)) / Theme.row / (portsOpen ? 2 : 1)
        return min(4.5, max(1.5, (rows - 0.5).rounded(.down) + 0.5))
    }
}
