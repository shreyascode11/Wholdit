import Foundation
import os

/// Asks macOS to eject. Never forces.
public struct VolumeActions: VolumeHandling {
    static let patience: Duration = .seconds(30)
    private let inspector = VolumeInspector()
    public init() {}

    public func mounted() -> [Volume] { inspector.mounted() }

    public func eject(_ volume: Volume) async -> EjectResult {
        let all = mounted()
        // Look it up again: another drive may have the same path by now.
        guard let current = all.first(where: { $0.id == volume.id }) else { return volume.isRoot ? .refused : .vanished }
        guard VolumeRules.mayEject(current, among: all) else { return .refused }
        guard current.name == volume.name, current.disk == volume.disk else { return .vanished }

        let result = await withCheckedContinuation { (continuation: CheckedContinuation<EjectResult, Never>) in
            let pending = OSAllocatedUnfairLock<CheckedContinuation<EjectResult, Never>?>(initialState: continuation)
            let answer: @Sendable (EjectResult) -> Void = { result in
                pending.withLock { c in defer { c = nil }; return c }?.resume(returning: result)
            }
            FileManager.default.unmountVolume(at: current.url, options: [.allPartitionsAndEjectDisk, .withoutUI]) { error in
                answer(error.map { Self.explain($0 as NSError) } ?? .ejected)
            }
            Task { try? await Task.sleep(for: Self.patience); answer(.noAnswer) }
        }
        // It was pulled out while macOS was trying.
        if case .failed = result, !mounted().contains(where: { $0.id == current.id }) { return .vanished }
        return result
    }

    static func explain(_ error: NSError) -> EjectResult {
        let pid = (error.userInfo[NSFileManagerUnmountDissentingProcessIdentifierErrorKey] as? NSNumber)?.int32Value
        let busy = (error.userInfo[NSUnderlyingErrorKey] as? NSError)?.code == 49168 // "device busy"
        guard pid != nil || busy else { return .failed(error.localizedDescription) }
        // This can be a different volume from the one we asked for.
        let volume = (error.userInfo[NSURLErrorKey] as? URL).map { URL(fileURLWithPath: $0.path, isDirectory: true) }
        return .blocked(by: pid, volume: volume)
    }
}
