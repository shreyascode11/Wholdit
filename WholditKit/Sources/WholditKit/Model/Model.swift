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
    /// The app that was asked about is itself running.
    case isRunning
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
    /// A copy that was started to run without any window.
    public var isInvisible = false
    /// It can have a window to bring to the front, or one with a question in it.
    public var canBeShown: Bool { kind == .app && !isInvisible }
}

public struct HostApp: Sendable, Hashable {
    public let name: String
    public let identity: ProcessIdentity
}

public enum Reason: Sendable {
    case heldBy(Blocker)
    /// The item itself, things inside it, or both.
    case locked(itself: ItemKind?, inside: Int)
    case lockedByOther(count: Int)
    /// The folder around the item is locked, which protects everything directly in it.
    case folderLocked(String)
    case noPermission(folder: String)
    case noPermissionInside(count: Int)
    /// In a shared folder such as `/tmp`, only the owner may delete something.
    case ownedByOther(folder: String)
    case accessRule(ItemKind)
    /// macOS says no, and we don't know why.
    case notAllowed
    case readOnlyVolume
    case protectedBySystem
    case missing
    /// A disk image that is open as a disk with this name.
    case openAsDisk(String)
}

/// Force quit is deliberately not here. Only `ProcessActions` can allow it, after a polite attempt.
public enum Remedy: Sendable {
    case reveal(ProcessIdentity)
    case quit(Blocker)
    case unlock([FileID])
    /// Goes through the drive screens, which have their own rules.
    case eject(URL)
    case explainOnly
}

public struct Finding: Sendable {
    public let reason: Reason
    public let remedy: Remedy
    public var blocker: Blocker? { if case .heldBy(let b) = reason { b } else { nil } }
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
