import Foundation

public enum ScanStatus: Sendable, Hashable {
    /// We saw all that macOS shows us. Processes of other users are left out without a warning.
    case finished
    case timedOut
    case cancelled
    case failed(String)

    var completeness: Completeness {
        switch self {
        case .finished: .complete
        case .timedOut: .partial("it took too long")
        case .cancelled: .partial("it was cancelled")
        case .failed(let why): .partial(why)
        }
    }
}

public struct ScanResult: Sendable {
    public let processes: [OpenFileProcess]
    public let status: ScanStatus
}

public protocol OpenFileScanning: Sendable {
    func file(_ url: URL) async -> ScanResult
    func folder(_ url: URL) async -> ScanResult
    func volumes(_ mountPoints: [URL]) async -> ScanResult
    func port(_ port: UInt16) async -> ScanResult
    /// Every listening port we are allowed to see.
    func listeners() async -> ScanResult
    func workingFolders(of pids: [pid_t]) async -> [pid_t: String]
    /// Everything in the Trash that one of the user's programs has open.
    func trash() async -> ScanResult
}

public struct LsofScanner: OpenFileScanning {
    private let runner: any CommandRunning
    public init(runner: any CommandRunning = CommandRunner()) { self.runner = runner }

    public func file(_ url: URL) async -> ScanResult { await scan(["-F0pcLfan", "--", url.path], .seconds(5)) }
    public func folder(_ url: URL) async -> ScanResult { await scan(["-F0pcLfan", "+D", url.path], .seconds(15)) }
    public func volumes(_ mountPoints: [URL]) async -> ScanResult { await scan(["-F0pcLfan", "--"] + mountPoints.map(\.path), .seconds(15)) }
    public func port(_ port: UInt16) async -> ScanResult { await scan(["-F0pcLfn", "-iTCP:\(port)", "-sTCP:LISTEN"], .seconds(5)) }

    public func listeners() async -> ScanResult { await scan(["-F0pcLfn", "-iTCP", "-sTCP:LISTEN"], .seconds(5)) }

    public func workingFolders(of pids: [pid_t]) async -> [pid_t: String] {
        guard !pids.isEmpty else { return [:] } // without -p, lsof would list everyone
        let list = pids.map(String.init).joined(separator: ",")
        let found = await scan(["-a", "-p", list, "-d", "cwd", "-F0n"], .seconds(5)).processes
        return Dictionary(found.compactMap { p in p.files.first.map { (p.pid, $0.name) } }, uniquingKeysWith: { first, _ in first })
    }

    /// The Trash can't be given to lsof, because we may not open it. So this asks for all open files and keeps those.
    public func trash() async -> ScanResult {
        let all = await scan(["-F0pcLfan", "-u", String(getuid())], .seconds(10))
        let inTrash = all.processes.compactMap { p in
            let files = p.files.filter { Trash.contains($0.name) }
            return files.isEmpty ? nil : OpenFileProcess(pid: p.pid, command: p.command, user: p.user, files: files)
        }
        return ScanResult(processes: inTrash, status: all.status)
    }

    private func scan(_ arguments: [String], _ timeout: Duration) async -> ScanResult {
        do {
            return Self.interpret(try await runner.run(URL(fileURLWithPath: "/usr/sbin/lsof"), ["-n", "-P", "-w"] + arguments, timeout: timeout))
        } catch is CancellationError {
            return ScanResult(processes: [], status: .cancelled)
        } catch {
            return ScanResult(processes: [], status: .failed("\(error)"))
        }
    }

    /// lsof exits with 1 for "nothing found", for errors, and sometimes with good results. So the output decides, not the code.
    static func interpret(_ output: CommandOutput) -> ScanResult {
        let parsed = LsofParser.parse(output.stdout)
        let firstError = String(decoding: output.stderr, as: UTF8.self).split(separator: "\n").first.map(String.init)
        let status: ScanStatus = switch output.outcome {
        case .timedOut: .timedOut
        case .signalled(let n): .failed("lsof was stopped by signal \(n)")
        case .exited: firstError.map(ScanStatus.failed) ?? (parsed.isTruncated ? .failed("lsof output was cut off") : .finished)
        }
        return ScanResult(processes: parsed.processes, status: status)
    }
}
