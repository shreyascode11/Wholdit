import Foundation

/// Answers "what has this open?" and "what holds this port?". Read-only.
/// Locks, permissions and ejecting come with their own inspectors in later milestones.
public struct OpenFileInspector: Sendable {
    private let scanner: any OpenFileScanning
    private let runner: any CommandRunning
    private let builder: BlockerBuilder
    private let probe: any PortProbing

    public init() { self.init(scanner: LsofScanner(), runner: CommandRunner(), resolver: ProcessResolver(), probe: PortProbe()) }
    init(scanner: any OpenFileScanning, runner: any CommandRunning, resolver: ProcessResolver, probe: any PortProbing) {
        self.scanner = scanner; self.runner = runner; self.builder = BlockerBuilder(resolver: resolver); self.probe = probe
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

    public func inspect(port: UInt16) async -> Diagnosis {
        let scan = await scanner.port(port)
        var rows = scan.processes
        var completeness = Self.completeness(scan.status)
        // lsof leaves out other users' ports. netstat can name them, but for some apps macOS makes it
        // print nothing and report success (see FINDINGS.md). So it may add names, and proves nothing else.
        if let output = try? await runner.run(URL(fileURLWithPath: "/usr/sbin/netstat"), ["-anv", "-p", "tcp"], timeout: .seconds(5)) {
            let pids = NetstatParser.listeners(output.stdout).filter { $0.port == port }.compactMap(\.pid)
            for pid in Set(pids).subtracting(rows.map(\.pid)).sorted() {
                rows.append(OpenFileProcess(pid: pid, command: "", user: "", files: []))
            }
        }
        var blockers = builder.blockers(from: rows, port: port)
        if blockers.isEmpty {
            switch probe.state(of: port) {
            case .free: completeness = .complete
            case .taken: completeness = .blockedButUnknown
            case .unsure: completeness = .partial("macOS gave no clear answer")
            }
        }
        for i in blockers.indices where blockers[i].kind == .devTool {
            blockers[i].project = await scanner.workingFolder(of: blockers[i].processes[0].pid).flatMap { BlockerBuilder.projectName(workingFolder: $0) }
        }
        return Diagnosis(target: .port(port), findings: blockers.map(Self.finding), completeness: completeness)
    }

    private func diagnosis(_ target: Target, _ scan: ScanResult) -> Diagnosis {
        Diagnosis(target: target, findings: builder.blockers(from: scan.processes).map(Self.finding), completeness: Self.completeness(scan.status))
    }

    private static func completeness(_ status: ScanStatus) -> Completeness {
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
