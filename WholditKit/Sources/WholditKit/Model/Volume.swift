import Foundation

public struct Volume: Sendable, Hashable, Identifiable {
    public var id: String { url.path }
    public let url: URL
    public let name: String
    /// The physical disk, such as `disk4`. Volumes with the same one eject together. `nil` for network drives.
    public let disk: String?
    /// `nil` when macOS doesn't say, as for disk images.
    public let isInternal: Bool?
    public let isRoot: Bool
    public let isVisible: Bool
    /// `nil` when it's one we don't know.
    public var format: DriveFormat?
    public var isReadOnly = false
    /// Its own name in the system, such as `disk4s1`, and the size of the whole disk under it.
    var device: String?
    var diskBytes: Int64?
    /// The same for everything that ejects together.
    var diskKey: String { disk ?? id }
}

public enum VolumeRules {
    /// Never the startup disk, anything sharing its hardware, or an internal volume.
    public static func mayEject(_ volume: Volume, among all: [Volume]) -> Bool {
        guard !volume.isRoot, volume.isVisible, volume.isInternal != true else { return false }
        guard let disk = volume.disk else { return true }
        return !all.contains { $0.isRoot && $0.disk == disk }
    }

    /// Everything that ejects along with `volume`, including itself and hidden volumes.
    public static func sharing(_ volume: Volume, among all: [Volume]) -> [Volume] {
        guard let disk = volume.disk else { return [volume] }
        let others = all.filter { $0.disk == disk && $0.id != volume.id }
        return [volume] + others
    }
}

public enum EjectResult: Sendable, Hashable {
    /// macOS confirmed it. Nothing else may lead to "Safe to unplug".
    case ejected
    case blocked(by: pid_t?, volume: URL?)
    /// It was gone before we could eject it, so macOS confirmed nothing.
    case vanished
    case refused
    /// Its volumes are off, but a program said no when macOS wanted to let go of the disk itself. macOS confirmed nothing.
    case stillHeld(by: pid_t?)
    case noAnswer
    case failed(String)
}

public protocol VolumeHandling: Sendable {
    func mounted() -> [Volume]
    func eject(_ volume: Volume) async -> EjectResult
}
