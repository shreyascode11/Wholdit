import DiskArbitration
import Foundation
import IOKit

/// The disk itself, under its volumes. Used when the volumes are already off, but a program kept macOS from letting go of the disk.
struct WholeDisk: Sendable {
    enum Answer: Sendable { case letGo, refused, none }

    let name: String
    /// A name like `disk4` is used again for the next drive. This number isn't.
    private let entry: UInt64

    init?(_ name: String) {
        guard let entry = Self.entry(name) else { return nil }
        self.name = name; self.entry = entry
    }

    /// The disks under these volumes, such as `disk7s1`. An APFS container is a disk of its own on top of the real one, which comes last.
    static func layers(under devices: [String]) -> [WholeDisk] {
        var found: [WholeDisk] = [], real: [WholeDisk] = []
        for device in devices {
            var chain = VolumeInspector.wholeDisks(under: device).compactMap { WholeDisk($0.name) }
            if let last = chain.popLast() { real.append(last) }
            found += chain
        }
        var seen: Set<UInt64> = []
        return (found + real).filter { seen.insert($0.entry).inserted }
    }

    var isPluggedIn: Bool { Self.entry(name) == entry }

    private static func entry(_ name: String) -> UInt64? {
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, name) else { return nil }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var id: UInt64 = 0
        return IORegistryEntryGetRegistryEntryID(service, &id) == KERN_SUCCESS ? id : nil
    }

    private final class Request: @unchecked Sendable {
        let session: DASession, answer: @Sendable (Answer) -> Void
        init(_ session: DASession, _ answer: @escaping @Sendable (Answer) -> Void) { self.session = session; self.answer = answer }
    }

    /// Asks politely. Any program can still say no.
    func eject(patience: Span) async -> Answer {
        await withCheckedContinuation { (continuation: CheckedContinuation<Answer, Never>) in
            let pending = Locked<CheckedContinuation<Answer, Never>?>(initialState: continuation)
            let answer: @Sendable (Answer) -> Void = { result in
                pending.withLock { c in defer { c = nil }; return c }?.resume(returning: result)
            }
            guard let session = DASessionCreate(kCFAllocatorDefault), let disk = DADiskCreateFromBSDName(kCFAllocatorDefault, session, name) else { return answer(.none) }
            DASessionSetDispatchQueue(session, DispatchQueue(label: "dev.wholdit.whole-disk"))
            let request = Unmanaged.passRetained(Request(session, answer)).toOpaque()
            DADiskEject(disk, DADiskEjectOptions(kDADiskEjectOptionDefault), { _, refusal, context in
                guard let context else { return }
                let request = Unmanaged<Request>.fromOpaque(context).takeRetainedValue()
                DASessionSetDispatchQueue(request.session, nil)
                request.answer(refusal == nil ? .letGo : .refused)
            }, request)
            Task { try? await Task.sleep(for: patience); answer(.none) }
        }
    }
}
