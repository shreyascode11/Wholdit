import CoreGraphics
import Foundation

/// An app that is open without anything to see: an invisible copy, or an app whose windows are all closed.
public struct HiddenApp: Sendable, Identifiable {
    public var id: UUID { blocker.id }
    public let blocker: Blocker
    /// Seconds since it was opened.
    public let age: TimeInterval
}

public struct HiddenReport: Sendable {
    /// Invisible copies first, then the ones that have been open the longest.
    public let apps: [HiddenApp]
    /// `false` when macOS gave no answer, so an empty list means nothing.
    public let isReliable: Bool
    /// Apps that macOS still lists as open although their program has ended. There is nothing to quit.
    public var ended: [String] = []
}

/// Whose window it is, and where. Never its title or what is in it.
struct WindowFacts: Sendable, Hashable {
    let owner: pid_t
    let frame: CGRect
    var isOnScreen = false
}
