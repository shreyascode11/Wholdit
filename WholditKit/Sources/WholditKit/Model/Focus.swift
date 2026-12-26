import Foundation

/// An app that came to the front, and the user didn't do it.
public struct FocusJump: Sendable, Identifiable {
    public var id: UUID { blocker.id }
    public let blocker: Blocker
    /// How often in the last hour.
    public let count: Int
    /// Seconds since the last time.
    public let age: TimeInterval
    /// The last time, keys were pressed before and after it.
    public let whileTyping: Bool
    /// It isn't running any more, so there is nothing to quit or show.
    public var hasClosed = false
    public var quitTarget: ProcessIdentity? { hasClosed ? nil : blocker.quitTarget }
}

/// How many seconds ago each kind of input was. Never which key or where.
struct InputTimes: Sendable, Hashable {
    /// Any mouse button, or a special key such as play.
    var click: TimeInterval
    var key: TimeInterval
    /// Command, Shift and the like.
    var modifier: TimeInterval
    /// Also moving the pointer, scrolling and swiping.
    var any: TimeInterval
    /// Key presses since the Mac started.
    var keyCount: UInt32
}
