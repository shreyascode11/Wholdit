import Foundation

public enum Target: Sendable, Hashable {
    case volume(URL)
    case item(URL)
    case port(UInt16)
}

/// Why we think something is a blocker. Only things that were actually seen.
public enum Evidence: Sendable, Hashable {
    case openFile(String)
    case workingFolder(String)
    case runningFrom(String)
    case listening(port: UInt16)
}

public struct Blocker: Sendable, Identifiable {
    public enum Kind: Sendable { case app, shell, devTool, system, unknown }

    public let id: UUID
    public let displayName: String
    public let kind: Kind
    public let processes: [ProcessIdentity]
    public let evidence: [Evidence]
    /// The one process that may be asked to quit. `nil` means: explain, don't offer.
    public let quitTarget: ProcessIdentity?
    /// The app that a shell or tool runs in. For showing, never for quitting.
    public let host: HostApp?
    /// For the icon.
    public let bundlePath: String?
    /// The project folder of a developer tool, when macOS tells us.
    public var project: String?
}

public struct HostApp: Sendable, Hashable {
    public let name: String
    public let identity: ProcessIdentity
}

public enum Reason: Sendable {
    case heldBy(Blocker)
    case locked(count: Int)
    case noPermission
    case readOnlyVolume
    case protectedBySystem
    case missing
}

public enum SettingsPane: Sendable, Hashable { case airPlay }

/// Force quit is deliberately not here. Only `ProcessActions` can allow it, after a polite attempt.
public enum Remedy: Sendable {
    case retry
    case reveal(ProcessIdentity)
    case quit(Blocker)
    case unlock(URL)
    case openSettings(SettingsPane)
    case copyCommand(String)
    case explainOnly
}

public struct Finding: Sendable {
    public let reason: Reason
    public let remedy: Remedy
}

public enum Completeness: Sendable, Hashable {
    /// We saw everything macOS lets us see. Without admin rights that leaves out other users' open files.
    case complete
    case partial(String)
    case blockedButUnknown
}

public struct Diagnosis: Sendable {
    public let target: Target
    public let findings: [Finding]
    public let completeness: Completeness
}
