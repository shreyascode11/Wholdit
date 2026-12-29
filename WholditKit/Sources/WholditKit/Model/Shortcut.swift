import Foundation

/// One look at Secure Input, the switch in macOS that hides typing from other apps while a password is entered.
struct SecureInputSample: Sendable, Hashable {
    struct Holder: Sendable, Hashable { let pid: pid_t, startSeconds: UInt64, startMicroseconds: UInt64 }
    /// Who is in front: the app that macOS names as the holder, Wholdit, or somebody else.
    enum Front: Sendable, Hashable { case holder, wholdit, other, unknown }
    /// Seconds on a clock that only goes forward.
    let time: TimeInterval
    let isOn: Bool
    /// `nil` when macOS names nobody, or Wholdit, which has no password field.
    let holder: Holder?
    let front: Front
}

/// Who hides the typing for longer than a password takes.
public enum SecureHolder: Sendable {
    case app(Blocker)
    case lockScreen
    /// macOS still names a process that has ended.
    case gone
    /// It is stuck, and macOS doesn't say by whom.
    case unnamed

    public var blocker: Blocker? { if case .app(let b) = self { b } else { nil } }
}

public enum ShortcutAnswer: Sendable {
    /// Nobody hides the typing.
    case free
    /// The app in front does, or did until Wholdit came to the front. That is how password fields work.
    /// While it's still on, the app is only the one in front, and nothing is proven.
    case inFront(Blocker?, stillOn: Bool)
    case stuck(SecureHolder)
}
