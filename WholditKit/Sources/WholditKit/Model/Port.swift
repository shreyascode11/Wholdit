import Foundation

/// What can be done about whoever holds a port.
public enum PortAdvice: Sendable, Hashable {
    case quit
    /// Docker, OrbStack or Colima. Closing it would stop every container.
    case container
    case airPlay
    /// Homebrew starts it again when it is closed.
    case brewService(String)
    case otherUser
    case system
    case closeYourself
}

public struct PortHolder: Sendable, Identifiable {
    public var id: UUID { blocker.id }
    public let blocker: Blocker
    public let advice: PortAdvice
    public let startedAt: Date?
    /// Seconds since it started, when it was looked at.
    public let age: TimeInterval?
}

public struct PortReport: Sendable, Identifiable {
    public var id: UInt16 { port }
    public let port: UInt16
    public let holders: [PortHolder]
    public let availability: PortAvailability
    /// Something to say first, such as that the server came back.
    public var note: String?
    /// Everyone on the port, including workers that aren't listed separately.
    let pids: Set<pid_t>
}

public struct PortList: Sendable {
    /// The user's own, with developer tools first.
    public let mine: [PortReport]
    public let system: [PortReport]
    /// `false` when the scan failed, so an empty list means nothing.
    public let isReliable: Bool
}
