import Foundation

public struct ResolvedProcess: Sendable {
    public let identity: ProcessIdentity
    public let displayName: String
    public let kind: Blocker.Kind
    /// The outermost `.app`, used to group helpers.
    public let bundlePath: String?
    public let host: HostApp?
    public let quitTarget: ProcessIdentity?
    /// Why this very process may not be ended, if so.
    public let refusal: Refusal?
}

/// Turns a PID into a name people know. Never guesses: a parent is only used when the process lives inside that app.
public struct ProcessResolver: Sendable {
    private let processes: any ProcessInspecting
    private let apps: any AppControlling
    private let safety: ProcessGuard

    public init() { self.init(processes: SystemProcesses(), apps: RunningApps(), guard: ProcessGuard()) }
    init(processes: any ProcessInspecting, apps: any AppControlling, guard safety: ProcessGuard) {
        self.processes = processes; self.apps = apps; self.safety = safety
    }

    /// `nil` when the process is gone.
    public func resolve(_ pid: pid_t) -> ResolvedProcess? {
        guard let snapshot = processes.snapshot(of: pid) else { return nil }
        let id = snapshot.identity
        let path = ProcessGuard.standardized(id.executablePath)
        let base = AppPath.baseName(path)

        func result(_ name: String, _ kind: Blocker.Kind, bundle: String? = nil, host: HostApp? = nil, quit: ProcessIdentity?) -> ResolvedProcess {
            let refusal = safety.refusal(for: id) ?? (ContainerTunnel.matches(id, processes) ? .containerEngine : nil)
            let target = quit.flatMap { refusal != .containerEngine && safety.refusal(for: $0) == nil ? $0 : nil }
            return ResolvedProcess(identity: id, displayName: name, kind: kind, bundlePath: bundle, host: host, quitTarget: target, refusal: refusal)
        }

        // Shells and tools first. Their parent app only hosts them.
        if ProcessNames.isShell(path) { return result(base, .shell, host: host(of: snapshot), quit: nil) }
        if let tool = ProcessNames.devTool(path) { return result(tool, .devTool, host: host(of: snapshot), quit: id) }

        // Chrome runs from a hidden copy of itself. Then the path has no app in it, but macOS still knows which app it is.
        let bundle = AppPath.outermostApp(in: path) ?? apps.app(for: pid)?.bundlePath.map(ProcessGuard.standardized).flatMap { AppPath.outermostApp(in: $0) }
        if ProcessGuard.isSystemPath(path) {
            return result(ProcessNames.system(base) ?? bundle.map(AppPath.appName) ?? base, .system, bundle: bundle, quit: nil)
        }
        if let bundle { return result(AppPath.appName(bundle), .app, bundle: bundle, quit: owner(of: snapshot, bundle: bundle)) }
        return result(base, .unknown, host: host(of: snapshot), quit: id)
    }

    /// The processes that started this one, nearest first.
    func ancestors(of pid: pid_t) -> [pid_t] {
        processes.snapshot(of: pid).map { chain(from: $0).dropFirst().map(\.identity.pid) } ?? []
    }

    /// The app's main process: this one, or a parent from the same bundle.
    private func owner(of start: ProcessSnapshot, bundle: String) -> ProcessIdentity? {
        chain(from: start).first { step in
            guard let path = apps.app(for: step.identity.pid)?.bundlePath else { return false }
            return ProcessGuard.standardized(path) == bundle
        }?.identity
    }

    private func host(of start: ProcessSnapshot) -> HostApp? {
        for step in chain(from: start).dropFirst() {
            if let app = apps.app(for: step.identity.pid), app.isRegular, let path = app.bundlePath {
                return HostApp(name: AppPath.appName(AppPath.outermostApp(in: path) ?? path), identity: step.identity)
            }
        }
        return nil
    }

    private func chain(from start: ProcessSnapshot) -> [ProcessSnapshot] {
        var steps = [start], seen: Set<pid_t> = [start.identity.pid]
        while let next = steps.last?.parentPID, next > 1, seen.insert(next).inserted, let s = processes.snapshot(of: next) { steps.append(s) }
        return steps
    }
}
