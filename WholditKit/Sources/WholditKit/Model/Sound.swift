import Foundation

/// A program that used the speakers, as Core Audio reported it.
struct HeardSound: Sendable {
    /// `nil` when it was gone before it could be named.
    let process: ResolvedProcess?
    let start: Date
    /// `nil` while it goes on.
    var end: Date?
}

/// A short sound that macOS played for someone else, as its own log tells it.
struct LoggedSound: Sendable, Hashable {
    let date: Date
    let pid: pid_t
    /// Cut off after 16 letters by macOS.
    let name: String
    /// Set for notifications. The app is `nil` when the log doesn't say clearly whose it was.
    var notification: Notification?
    struct Notification: Sendable, Hashable { let app: String? }
}

/// One line in "Who made that sound?".
public struct SoundMaker: Sendable, Identifiable {
    public enum Kind: Sendable, Hashable { case player, short, notification }
    public let id: UUID
    /// `nil` when macOS doesn't say who it was.
    public let blocker: Blocker?
    public let kind: Kind
    public let isPlaying: Bool
    /// Seconds since it was last heard, when it was looked at.
    public let age: TimeInterval
    /// For notifications: whose settings to open.
    public let notificationApp: String?
    /// The browser to look for tabs in, if it is one that we know.
    public var browser: ProcessIdentity?
    /// The tabs that play, when Wholdit may look at them.
    public var tabs: [PlayingTab] = []

    /// What can be brought to the front: the app itself, or the one a tool was started from.
    public var showTarget: ProcessIdentity? { blocker.flatMap { $0.kind == .app ? $0.quitTarget : $0.host?.identity } }
}

public struct SoundReport: Sendable {
    /// Playing now first, then the latest.
    public let makers: [SoundMaker]
    /// `false` when a sound could have been missed because Wholdit opened only a short time ago.
    public let coversEverything: Bool
    /// `false` when macOS gave no answer at all, so an empty list means nothing.
    public let isReliable: Bool
}
