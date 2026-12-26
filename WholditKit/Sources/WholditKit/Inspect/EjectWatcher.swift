import DiskArbitration
import Foundation
import IOKit

public enum EjectNews: Sendable, Hashable {
    /// Something asked macOS to eject this volume. How that went isn't known yet.
    case asked(String)
    /// macOS let go of it while it was still plugged in, so it wasn't pulled out.
    case released(String)

    public var path: String { switch self { case .asked(let p), .released(let p): p } }
}

/// Hears about every eject on this Mac, whoever started it. It only listens and never says no.
public final class EjectWatcher: Sendable {
    /// Only touched on `queue`.
    private final class Listener: @unchecked Sendable {
        let onNews: @Sendable (EjectNews) -> Void
        var paths: [String: String] = [:]
        init(_ onNews: @escaping @Sendable (EjectNews) -> Void) { self.onNews = onNews }

        func asked(_ disk: DADisk) {
            guard let path = Self.path(disk) else { return }
            if let name = Self.name(disk) { paths[name] = path }
            onNews(.asked(path))
        }
        func pathChanged(_ disk: DADisk) {
            guard Self.path(disk) == nil, let name = Self.name(disk), let old = paths.removeValue(forKey: name), Self.isPluggedIn(name) else { return }
            onNews(.released(old))
        }

        static func name(_ disk: DADisk) -> String? { DADiskGetBSDName(disk).map { String(cString: $0) } }
        static func path(_ disk: DADisk) -> String? {
            let facts = DADiskCopyDescription(disk) as? [String: Any]
            return (facts?[kDADiskDescriptionVolumePathKey as String] as? URL)?.path
        }
        static func isPluggedIn(_ name: String) -> Bool {
            guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, name) else { return false }
            let entry = IOServiceGetMatchingService(kIOMainPortDefault, matching)
            defer { if entry != 0 { IOObjectRelease(entry) } }
            return entry != 0
        }
    }

    /// macOS waits for our answer before it ejects, so this never shares a queue with slow work.
    private let queue = DispatchQueue(label: "dev.wholdit.eject-watcher", qos: .userInitiated)
    private nonisolated(unsafe) let session: DASession?
    private let listener: Listener

    public init(onNews: @escaping @Sendable (EjectNews) -> Void) {
        listener = Listener(onNews)
        session = DASessionCreate(kCFAllocatorDefault)
        guard let session else { return } // no news, but everything else still works
        let context = Unmanaged.passUnretained(listener).toOpaque()
        DARegisterDiskUnmountApprovalCallback(session, nil, { disk, context in
            context.map { Unmanaged<Listener>.fromOpaque($0).takeUnretainedValue().asked(disk) }
            return nil // no objection
        }, context)
        DARegisterDiskDescriptionChangedCallback(session, nil, [kDADiskDescriptionVolumePathKey] as CFArray, { disk, _, context in
            context.map { Unmanaged<Listener>.fromOpaque($0).takeUnretainedValue().pathChanged(disk) }
        }, context)
        DASessionSetDispatchQueue(session, queue)
    }

    deinit {
        guard let session else { return }
        DASessionSetDispatchQueue(session, nil)
        queue.async { [listener] in withExtendedLifetime(listener) {} } // a last call may still be running
    }
}
