import Foundation

/// Answers "who holds this port?". Read-only.
public struct PortInspector: Sendable {
    private let scanner: any OpenFileScanning
    private let runner: any CommandRunning
    private let resolver: ProcessResolver
    private let probe: any PortProbing
    private let isHomebrewService: @Sendable (String) -> Bool
    private let now: @Sendable () -> Date

    public init() {
        self.init(scanner: LsofScanner(), runner: CommandRunner(), resolver: ProcessResolver(), probe: PortProbe(),
                  isHomebrewService: { HomebrewServices.isService($0) }, now: { Date() })
    }
    init(scanner: any OpenFileScanning, runner: any CommandRunning, resolver: ProcessResolver, probe: any PortProbing,
         isHomebrewService: @escaping @Sendable (String) -> Bool, now: @escaping @Sendable () -> Date) {
        self.scanner = scanner; self.runner = runner; self.resolver = resolver; self.probe = probe
        self.isHomebrewService = isHomebrewService; self.now = now
    }

    public func check(_ port: UInt16) async -> PortReport {
        var rows = await scanner.port(port).processes
        // lsof leaves out other users' ports. netstat can name them, but for some apps macOS makes it
        // print nothing and report success (see FINDINGS.md). So it may add names, and proves nothing else.
        if let output = try? await runner.run(URL(fileURLWithPath: "/usr/sbin/netstat"), ["-anv", "-p", "tcp"], timeout: .seconds(5)) {
            let pids = NetstatParser.listeners(output.stdout).filter { $0.port == port }.compactMap(\.pid)
            for pid in Set(pids).subtracting(rows.map(\.pid)).sorted() { rows.append(OpenFileProcess(pid: pid, command: "", user: "", files: [])) }
        }
        let report = report(port, rows)
        return await addingProjects(to: [report])[0]
    }

    public func list() async -> PortList {
        let scan = await scanner.listeners()
        var rows: [UInt16: [OpenFileProcess]] = [:]
        for process in scan.processes {
            // IPv4 and IPv6 are separate rows for the same port.
            for port in Set(process.files.compactMap { Self.port(in: $0.name) }) { rows[port, default: []].append(process) }
        }
        let all = await addingProjects(to: rows.map { report($0.key, $0.value) }.filter { !$0.holders.isEmpty })
        func rank(_ r: PortReport) -> Int { r.holders.map { [.devTool: 0, .unknown: 1, .shell: 1, .app: 2, .system: 3][$0.blocker.kind] ?? 2 }.min() ?? 3 }
        let sorted = all.sorted { (rank($0), $0.port) < (rank($1), $1.port) }
        return PortList(mine: sorted.filter { rank($0) < 3 }, system: sorted.filter { rank($0) == 3 }, isReliable: scan.status == .finished)
    }

    /// Who started this, when that is a program worth naming.
    func starter(of holder: PortHolder) -> String? {
        guard let pid = holder.blocker.processes.first?.pid, let parent = resolver.ancestors(of: pid).first, let p = resolver.resolve(parent) else { return nil }
        return p.kind == .shell || p.kind == .system ? nil : p.displayName
    }

    static func port(in name: String) -> UInt16? { name.split(separator: ":").last.flatMap { UInt16($0) } }

    private func report(_ port: UInt16, _ rows: [OpenFileProcess]) -> PortReport {
        // Workers share the port with the process that started them, and come back if only they are closed.
        let pids = Set(rows.map(\.pid))
        let leaders = rows.filter { pids.isDisjoint(with: resolver.ancestors(of: $0.pid)) }
        let holders = BlockerBuilder(resolver: resolver).blockers(from: leaders, port: port).map { holder($0, port) }
        return PortReport(port: port, holders: holders, availability: holders.isEmpty ? probe.state(of: port) : .taken, note: nil, pids: pids)
    }

    private func holder(_ blocker: Blocker, _ port: UInt16) -> PortHolder {
        let id = blocker.processes[0]
        let start = Date(timeIntervalSince1970: TimeInterval(id.startSeconds))
        return PortHolder(blocker: blocker, advice: advice(blocker, port), startedAt: start, age: max(0, now().timeIntervalSince(start)))
    }

    private func advice(_ blocker: Blocker, _ port: UInt16) -> PortAdvice {
        let id = blocker.processes[0]
        let refusal = resolver.resolve(id.pid)?.refusal
        if refusal == .containerEngine { return .container }
        if blocker.kind == .system {
            return [5000, 7000].contains(port) && AppPath.baseName(id.executablePath) == "ControlCenter" ? .airPlay : .system
        }
        if refusal == .otherUser { return .otherUser }
        if blocker.host == nil, let formula = HomebrewServices.formula(in: id.executablePath), isHomebrewService(formula) { return .brewService(formula) }
        return blocker.quitTarget == nil ? .closeYourself : .quit
    }

    private func addingProjects(to reports: [PortReport]) async -> [PortReport] {
        let tools = Set(reports.flatMap(\.holders).filter { $0.blocker.kind == .devTool }.map { $0.blocker.processes[0].pid })
        let folders = await scanner.workingFolders(of: tools.sorted())
        return reports.map { report in
            let holders = report.holders.map { h in
                var blocker = h.blocker
                blocker.project = folders[blocker.processes[0].pid].flatMap { BlockerBuilder.projectName(workingFolder: $0) }
                return PortHolder(blocker: blocker, advice: h.advice, startedAt: h.startedAt, age: h.age)
            }
            return PortReport(port: report.port, holders: holders, availability: report.availability, note: report.note, pids: report.pids)
        }
    }
}
