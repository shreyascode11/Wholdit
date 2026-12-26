import Foundation

/// One request to macOS not to sleep.
struct SleepClaim: Sendable, Hashable {
    enum What: Sendable { case mac, screen }
    let pid: pid_t
    let what: What
    let usesSound: Bool
    let since: Date?
}

/// An app or tool that keeps this Mac awake.
public struct SleepHolder: Sendable, Identifiable {
    public var id: UUID { blocker.id }
    public let blocker: Blocker
    public let keepsScreenOn: Bool
    public let usesSound: Bool
    /// Seconds since its oldest request, when it was looked at.
    public let age: TimeInterval?
}

public struct SleepReport: Sendable {
    /// The user's own, longest first.
    public let mine: [SleepHolder]
    public let system: [SleepHolder]
    /// This Mac is set to never sleep by itself.
    public let neverSleeps: Bool
    /// `false` when macOS gave no answer, so an empty list means nothing.
    public let isReliable: Bool

    public var canSleep: Bool { isReliable && !neverSleeps && mine.isEmpty && system.isEmpty }
}
