import Foundation

/// How the files on a drive are organised. It decides which computers can use the drive.
public enum DriveFormat: Sendable, Hashable {
    case exFAT, fat32, fat, ntfs, apfs, macExtended

    /// From `statfs`. `nil` for anything else: a wrong name is worse than no name.
    init?(type: String, subtype: UInt32) {
        switch type {
        case "exfat": self = .exFAT
        case "msdos": self = subtype == 2 ? .fat32 : .fat
        case "ntfs": self = .ntfs
        case "apfs": self = .apfs
        case "hfs": self = .macExtended
        default: return nil
        }
    }
    /// The same name that Disk Utility uses.
    public var name: String {
        switch self { case .exFAT: "exFAT"; case .fat32: "FAT32"; case .fat: "FAT"; case .ntfs: "NTFS"; case .apfs: "APFS"; case .macExtended: "Mac OS Extended" }
    }
}

/// Where a drive can be used.
public struct DriveFit: Sendable, Hashable {
    public let format: DriveFormat
    public let windowsCanUse: Bool
    public let macCanWrite: Bool
    public var worksOnBoth: Bool { windowsCanUse && macCanWrite }
    /// The biggest single file it can hold, when that is small enough to matter.
    public let biggestFile: Int64?

    public init(_ format: DriveFormat, isReadOnly: Bool) {
        self.format = format
        windowsCanUse = switch format { case .exFAT, .fat32, .fat, .ntfs: true; case .apfs, .macExtended: false }
        macCanWrite = !isReadOnly
        biggestFile = switch format { case .fat32: 4_294_967_295; case .fat: 2_147_483_647; default: nil }
    }
}

extension Volume {
    public var fit: DriveFit? { format.map { DriveFit($0, isReadOnly: isReadOnly) } }
}
