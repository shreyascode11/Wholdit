import Observation

/// What only the window knows: a drag over it, and whether Settings is showing.
@MainActor @Observable final class PanelState {
    var isOver = false
    var showsSettings = false
}
