import Darwin
import Foundation
import IOKit

public struct VolumeInspector: Sendable {
    public init() {}

    public func mounted() -> [Volume] {
        var table: UnsafeMutablePointer<statfs>?
        let count = Int(getmntinfo_r_np(&table, MNT_NOWAIT)) // doesn't wait for a drive that hangs
        guard count > 0, let table else { return [] }
        defer { free(table) }
        return (0..<count).map { i in
            var row = table[i]
            let path = withUnsafeBytes(of: &row.f_mntonname, Self.text), device = withUnsafeBytes(of: &row.f_mntfromname, Self.text)
            let url = URL(fileURLWithPath: path, isDirectory: true)
            let visible = row.f_flags & UInt32(MNT_DONTBROWSE) == 0
            let values = visible ? try? url.resourceValues(forKeys: [.volumeNameKey, .volumeIsInternalKey]) : nil
            let name = device.hasPrefix("/dev/") ? String(device.dropFirst(5)) : nil, disk = name.flatMap(Self.physicalDisk)
            var volume = Volume(url: url, name: values?.volumeName ?? url.lastPathComponent,
                          disk: disk?.name,
                          isInternal: values?.volumeIsInternal, isRoot: path == "/", isVisible: visible)
            volume.format = DriveFormat(type: withUnsafeBytes(of: &row.f_fstypename, Self.text), subtype: row.f_fssubtype)
            volume.isReadOnly = row.f_flags & UInt32(MNT_RDONLY) != 0
            (volume.device, volume.diskBytes) = (name, disk?.bytes)
            return volume
        }
    }

    private static func text(_ bytes: UnsafeRawBufferPointer) -> String { String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self) }

    /// Walks up to the last whole disk. An APFS volume sits on a virtual disk, which sits on the real one.
    static func physicalDisk(_ bsdName: String) -> (name: String, bytes: Int64)? { wholeDisks(under: bsdName).last }

    /// From the nearest whole disk to the real one.
    static func wholeDisks(under bsdName: String) -> [(name: String, bytes: Int64)] {
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName) else { return [] }
        var entry = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        var disks: [(name: String, bytes: Int64)] = []
        while entry != 0 {
            func property(_ key: String) -> Any? { IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
            if IOObjectConformsTo(entry, "IOMedia") != 0, property("Whole") as? Bool == true, let name = property("BSD Name") as? String { disks.append((name, (property("Size") as? NSNumber)?.int64Value ?? 0)) }
            var parent: io_registry_entry_t = 0
            let found = IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent) == KERN_SUCCESS
            IOObjectRelease(entry)
            entry = found ? parent : 0
        }
        return disks
    }
}
