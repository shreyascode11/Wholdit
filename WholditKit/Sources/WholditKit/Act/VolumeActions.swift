import Foundation
import os

/// Asks macOS to eject. Never forces.
public struct VolumeActions: VolumeHandling {
    static let patience: Span = .seconds(30)
    /// How long we keep asking for the disk alone.
    static let lastStep: Span = .seconds(6)
    private let inspector = VolumeInspector()
    public init() {}

    public func mounted() -> [Volume] { inspector.mounted() }

    public func eject(_ volume: Volume) async -> EjectResult {
        let all = mounted()
        // Look it up again: another drive may have the same path by now.
        guard let current = all.first(where: { $0.id == volume.id }) else { return volume.isRoot ? .refused : .vanished }
        guard VolumeRules.mayEject(current, among: all) else { return .refused }
        guard current.name == volume.name, current.disk == volume.disk else { return .vanished }

        let layers = WholeDisk.layers(under: all.filter { $0.diskKey == current.diskKey }.compactMap(\.device))

        let result = await withCheckedContinuation { (continuation: CheckedContinuation<EjectResult, Never>) in
            let pending = Locked<CheckedContinuation<EjectResult, Never>?>(initialState: continuation)
            let answer: @Sendable (EjectResult) -> Void = { result in
                pending.withLock { c in defer { c = nil }; return c }?.resume(returning: result)
            }
            FileManager.default.unmountVolume(at: current.url, options: [.allPartitionsAndEjectDisk, .withoutUI]) { error in
                answer(error.map { Self.explain($0 as NSError) } ?? .ejected)
            }
            Task { try? await Task.sleep(for: Self.patience); answer(.noAnswer) }
        }
        switch result {
        case .failed: return await finish(current, layers, result, refusedBy: nil)
        case .blocked(let pid, _): return await finish(current, layers, result, refusedBy: pid)
        default: return result
        }
    }

    /// macOS takes the volumes off first and lets go of the disk last. When a program says no to that last step, the volumes are
    /// gone from the list, but the disk is still in use. That is often over in a moment, so we ask again for the disk alone.
    private func finish(_ volume: Volume, _ layers: [WholeDisk], _ result: EjectResult, refusedBy pid: pid_t?) async -> EjectResult {
        let all = mounted()
        guard !all.contains(where: { $0.id == volume.id }) else { return result }
        // It was pulled out while macOS was trying.
        guard let disk = layers.last, disk.isPluggedIn else { return .vanished }
        let end = Moment.now + Self.lastStep
        while .now < end {
            try? await Task.sleep(for: .milliseconds(500))
            guard disk.isPluggedIn else { return .vanished }
            // Something else on it is mounted, maybe again. That is not ours to eject any more.
            guard !mounted().contains(where: { $0.disk == disk.name }) else { return result }
            switch await letGo(layers) {
            case .letGo: return .ejected
            case .none: return .noAnswer
            case .refused: continue
            }
        }
        return .stillHeld(by: pid.flatMap { $0 > 0 ? $0 : nil })
    }

    /// Asks about every layer, like macOS does. A program that says no to an APFS container must not be passed by.
    private func letGo(_ layers: [WholeDisk]) async -> WholeDisk.Answer {
        for (n, layer) in layers.enumerated() where layer.isPluggedIn || n == layers.count - 1 {
            let answer = await layer.eject(patience: Self.patience)
            guard answer == .letGo else { return answer }
        }
        return .letGo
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
