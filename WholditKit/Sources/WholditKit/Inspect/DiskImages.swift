import Foundation

protocol DiskImageReading: Sendable {
    /// Where the disks inside this image file are mounted right now.
    func mountPoints(of file: URL) async -> [URL]
}

/// A disk image can't be deleted while it's open as a disk, and waiting never helps.
struct DiskImages: DiskImageReading {
    static let kinds: Set<String> = ["dmg", "iso", "img", "cdr", "sparseimage", "sparsebundle"]
    var runner: any CommandRunning = CommandRunner()

    func mountPoints(of file: URL) async -> [URL] {
        guard Self.kinds.contains(file.pathExtension.lowercased()),
              let out = try? await runner.run(URL(fileURLWithPath: "/usr/bin/hdiutil"), ["info", "-plist"], timeout: .seconds(3)) else { return [] }
        return Self.mountPoints(of: ProcessGuard.resolved(file.path), in: out.stdout)
    }

    static func mountPoints(of path: String, in plist: Data) -> [URL] {
        let info = try? PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
        let images = info?["images"] as? [[String: Any]] ?? []
        return images.filter { ($0["image-path"] as? String).map(ProcessGuard.resolved) == path }
            .flatMap { $0["system-entities"] as? [[String: Any]] ?? [] }
            .compactMap { $0["mount-point"] as? String }.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }
}
