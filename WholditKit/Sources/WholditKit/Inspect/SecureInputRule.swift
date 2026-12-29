import Foundation

/// Decides whether Secure Input is stuck or just in use.
///
/// Every password field lets go as soon as another app comes to the front. So it's stuck when
/// - the process that macOS names has had it for ten seconds behind another app, or
/// - it stays on for ten seconds while Wholdit itself is in front. Then nobody is typing a password, but there may be no name.
struct SecureInputRule: Sendable {
    typealias Holder = SecureInputSample.Holder
    enum Verdict: Sendable, Hashable {
        case off
        /// On, and too early to say.
        case watching
        /// On, and macOS names the app in front. That is normal, and on macOS 27 it says that whoever holds it.
        case inFront(Holder)
        case stuck(Holder?)
    }
    static let longEnough: TimeInterval = 10
    /// With a longer pause between two looks, it could have been off in between.
    static let longestPause: TimeInterval = 3

    private var last: TimeInterval?
    private var behind: (holder: Holder, since: TimeInterval)?
    private var underWholdit: TimeInterval?
    /// `.some(nil)` is stuck without a name.
    private var proven: Holder??

    mutating func add(_ s: SecureInputSample) -> Verdict {
        if !s.isOn || last.map({ s.time - $0 > Self.longestPause }) == true { self = SecureInputRule() }
        last = s.time
        guard s.isOn else { return .off }

        if let holder = s.holder, s.front == .other || s.front == .wholdit {
            if behind?.holder != holder { behind = (holder, s.time) }
        } else { behind = nil }
        if s.holder == nil, s.front == .wholdit { underWholdit = underWholdit ?? s.time } else { underWholdit = nil }

        if case .some(.some(let holder)) = proven, holder != s.holder { proven = nil } // it has let go, and somebody else has it
        if let behind, s.time - behind.since >= Self.longEnough { proven = .some(behind.holder) }
        if proven == nil, let since = underWholdit, s.time - since >= Self.longEnough { proven = .some(nil) }

        if let proven { return .stuck(proven) }
        if let holder = s.holder, s.front == .holder { return .inFront(holder) }
        return .watching
    }
}
