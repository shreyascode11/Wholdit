import Foundation

/// Answers "what has this open?". Read-only.
/// Locks, permissions and ejecting come with their own inspectors in later milestones.
public struct OpenFileInspector: Sendable {
    private let scanner: any OpenFileScanning
    private let builder: BlockerBuilder

    public init() { self.init(scanner: LsofScanner(), resolver: ProcessResolver()) }
    init(scanner: any OpenFileScanning, resolver: ProcessResolver) {
        self.scanner = scanner; self.builder = BlockerBuilder(resolver: resolver)
    }

    public func inspect(_ url: URL) async -> Diagnosis {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            let gone = errno == ENOENT || errno == ENOTDIR
            return Diagnosis(target: .item(url), findings: gone ? [Finding(reason: .missing, remedy: .explainOnly)] : [],
                             completeness: gone ? .complete : .partial(String(cString: strerror(errno))))
        }
        if (try? url.resourceValues(forKeys: [.isVolumeKey]))?.isVolume == true {
            return await diagnosis(.volume(url), scanner.volumes([url]))
        }
        let isFolder = info.st_mode & S_IFMT == S_IFDIR
        return await diagnosis(.item(url), isFolder ? scanner.folder(url) : scanner.file(url))
    }

    private func diagnosis(_ target: Target, _ scan: ScanResult) -> Diagnosis {
        Diagnosis(target: target, findings: builder.blockers(from: scan.processes).map(Self.finding), completeness: Self.completeness(scan.status))
    }

    static func completeness(_ status: ScanStatus) -> Completeness {
        switch status {
        case .finished: .complete
        case .timedOut: .partial("it took too long")
        case .cancelled: .partial("it was cancelled")
        case .failed(let why): .partial(why)
        }
    }

    private static func finding(_ blocker: Blocker) -> Finding {
        let remedy: Remedy = if blocker.kind == .shell { blocker.host.map { .reveal($0.identity) } ?? .explainOnly }
        else if blocker.quitTarget != nil { .quit(blocker) }
        else { .explainOnly }
        return Finding(reason: .heldBy(blocker), remedy: remedy)
    }
}
