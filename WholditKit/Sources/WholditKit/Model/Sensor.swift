import Foundation

/// What macOS shows a coloured dot for in the menu bar.
public enum Sensor: Int, Sendable, Hashable, CaseIterable, Comparable {
    case camera, microphone, screen
    public static func < (a: Sensor, b: Sensor) -> Bool { a.rawValue < b.rawValue }
}

/// One line of macOS's log: everything that is in use from this moment on.
struct SensorEntry: Sendable, Hashable {
    struct Use: Sendable, Hashable { let sensor: Sensor, app: String }
    let date: Date
    /// The Control Center that wrote it. After a restart, a new one starts from nothing.
    let writer: pid_t
    let uses: Set<Use>
}

/// An app that uses the camera, the microphone or the screen, or did a moment ago.
public struct SensorUse: Sendable, Identifiable {
    public let id: UUID
    /// `nil` when the camera is on and macOS doesn't say for whom.
    public let blocker: Blocker?
    public let sensors: [Sensor]
    /// Seconds since all of them were on, when it was looked at.
    public let age: TimeInterval?
    /// Seconds since it ended. `nil` while it goes on.
    public let ended: TimeInterval?
    public var isOn: Bool { ended == nil }
}

public struct SensorReport: Sendable {
    /// On now first, then what ended in the last two minutes.
    public let uses: [SensorUse]
    /// `false` when macOS gave no answer, so an empty list means nothing.
    public let isReliable: Bool
    public var on: [SensorUse] { uses.filter(\.isOn) }
}
