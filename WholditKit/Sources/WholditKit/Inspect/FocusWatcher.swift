import class AppKit.NSRunningApplication
import class AppKit.NSWorkspace
import CoreGraphics
import Foundation

protocol InputReading: Sendable { func now() -> InputTimes }

/// Needs no permission, because macOS tells only when, not what.
struct SystemInput: InputReading {
    func now() -> InputTimes {
        func ago(_ types: [UInt32]) -> TimeInterval {
            types.compactMap { CGEventType(rawValue: $0) }.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
        }
        let special: UInt32 = 14, anything = UInt32.max // NX_SYSDEFINED and kCGAnyInputEventType, which Swift has no names for
        return InputTimes(click: ago([CGEventType.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp].map(\.rawValue) + [special]),
                          key: ago([CGEventType.keyDown.rawValue]), modifier: ago([CGEventType.flagsChanged.rawValue]), any: ago([anything]),
                          keyCount: CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown))
    }
}

/// Decides if an app came to the front by itself. When in doubt, the answer is no: blaming the wrong app is worse than staying silent.
enum FocusRules {
    enum Verdict: Sendable { case byItself, whileTyping }
    /// macOS counts input up to half a second late, so the first look back has to wait at least that long.
    static let settle: TimeInterval = 0.6
    static let typing: TimeInterval = 1
    /// How long an app may take to follow a click.
    static let slowest: TimeInterval = 3

    /// - Parameters:
    ///   - start: when the app came to the front
    ///   - early: `settle` seconds later
    ///   - late: `typing` seconds after that
    ///   - appAge: how long the app had been running
    static func verdict(start: InputTimes, early: InputTimes, late: InputTimes, appAge: TimeInterval, spaceChanged: Bool) -> Verdict? {
        // Seconds before it came. Below zero means after.
        let click = early.click - settle, key = early.key - settle, modifier = early.modifier - settle, any = early.any - settle
        guard click > slowest, modifier > slowest / 2 else { return nil }
        // Someone may have swiped to another desktop, which brings its app forward.
        if spaceChanged, any < slowest { return nil }
        // An app that is still opening was probably opened by the user, who may have done other things since.
        if appAge < 30, min(click, key, modifier) < appAge + slowest { return nil }
        if key > slowest { return .byItself }
        // Return can open an app, too. Whoever does that waits for it, but whoever is interrupted types on.
        return start.key < 1.5 && late.keyCount &- early.keyCount >= 3 ? .whileTyping : nil
    }

    /// The lock screen and the screen saver. What comes forward after them is no surprise either.
    static func isLockScreen(_ path: String) -> Bool {
        ProcessGuard.isSystemPath(path) && ["loginwindow", "screensaverengine"].contains(AppPath.baseName(path).lowercased())
    }
}

/// Tells which app comes to the front, and when another desktop does.
@MainActor final class FrontWatcher {
    enum News: Sendable { case front(pid_t), space }
    private var tokens: [any NSObjectProtocol] = []

    init(_ tell: @escaping @MainActor (News) -> Void) {
        let center = NSWorkspace.shared.notificationCenter
        tokens = [
            center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
                guard let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier else { return }
                MainActor.assumeIsolated { tell(.front(pid)) }
            },
            center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { tell(.space) } },
        ]
    }
    static var front: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }
}
