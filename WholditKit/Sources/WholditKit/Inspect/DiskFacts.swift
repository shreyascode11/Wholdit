import Darwin
import Foundation
import IOKit

/// Where a copy would go.
public struct Place: Sendable, Hashable {
    /// The physical disk under it. `nil` for a network drive.
    var disk: String?
    var free: Int64
    var fit: DriveFit?
    var isReadOnly = false
}

/// What has to be known about a disk before anyone is told to erase it.
protocol DiskFacts: Sendable {
    /// There is more on this disk than this one volume. Erasing would take that too.
    func hasOtherParts(_ volume: Volume) -> Bool
    func isTimeMachine(_ volume: Volume) -> Bool
    func place(_ folder: URL) -> Place?
}

struct RealDiskFacts: DiskFacts {
    /// Small parts that every erase makes again: one for starting a computer, and one that Windows reserves.
    private static let ownParts: Set<String> = ["C12A7328-F81F-11D2-BA4B-00A0C93EC93B", "E3C9E316-0B5C-4DB8-817D-F92DF00215AE"]

    func hasOtherParts(_ volume: Volume) -> Bool {
        guard let disk = volume.disk, let own = volume.device else { return true }
        let parts = Self.parts(of: disk)
        // Anything unexpected counts as another part.
        return !parts.contains(own) || parts.count > 1
    }
    /// Also those that aren't mounted, or that macOS can't read.
    static func parts(of disk: String) -> [String] {
        var out: [String] = [], all: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOMedia"), &all) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(all) }
        while case let entry = IOIteratorNext(all), entry != 0 {
            defer { IOObjectRelease(entry) }
            func property(_ key: String) -> Any? { IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
            guard property("Leaf") as? Bool == true, let name = property("BSD Name") as? String, VolumeInspector.physicalDisk(name)?.name == disk,
                  !ownParts.contains((property("Content") as? String ?? "").uppercased()) else { continue }
            out.append(name)
        }
        return out
    }

    func isTimeMachine(_ volume: Volume) -> Bool {
        if FileManager.default.fileExists(atPath: volume.url.appendingPathComponent("Backups.backupdb").path) { return true }
        guard let device = volume.device, let matching = IOBSDNameMatching(kIOMainPortDefault, 0, device) else { return false }
        let entry = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard entry != 0 else { return false }
        defer { IOObjectRelease(entry) }
        let roles = IORegistryEntryCreateCFProperty(entry, "Role" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String]
        return roles?.contains("Backup") ?? false
    }

    func place(_ folder: URL) -> Place? {
        var facts = statfs()
        guard statfs(folder.path, &facts) == 0 else { return nil }
        func text<T>(_ field: T) -> String { withUnsafeBytes(of: field) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) } }
        let device = text(facts.f_mntfromname), isReadOnly = facts.f_flags & UInt32(MNT_RDONLY) != 0 || access(folder.path, W_OK) != 0
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        // The first one also counts what macOS clears by itself when it's needed, but not every disk has it.
        let free = max(values?.volumeAvailableCapacityForImportantUsage ?? 0, Int64(values?.volumeAvailableCapacity ?? 0))
        return Place(disk: device.hasPrefix("/dev/") ? VolumeInspector.physicalDisk(String(device.dropFirst(5)))?.name : nil, free: free,
                     fit: DriveFormat(type: text(facts.f_fstypename), subtype: facts.f_fssubtype).map { DriveFit($0, isReadOnly: isReadOnly) }, isReadOnly: isReadOnly)
    }
}
