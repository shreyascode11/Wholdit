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
    public var isInvisible = false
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

    /// Whether this very process still runs, and not a newer one with the same number.
    func isRunning(_ id: ProcessIdentity) -> Bool { processes.snapshot(of: id.pid).map { $0.identity.startSeconds == id.startSeconds && $0.identity.startMicroseconds == id.startMicroseconds } ?? false }

    /// The same program, started again after that moment. In seconds since 1970.
    func newCopy(of old: ProcessIdentity, among pids: [pid_t], since: UInt64) -> ProcessIdentity? {
        guard !old.executablePath.isEmpty else { return nil }
        return pids.lazy.compactMap { processes.snapshot(of: $0)?.identity }.first { $0.executablePath == old.executablePath && $0.userID == old.userID && $0.startSeconds >= since && $0 != old }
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
            if base.hasPrefix(ProcessNames.webHelper), let (app, owner) = webOwner(of: pid) { return result(AppPath.appName(app), .app, bundle: app, quit: owner) }
            return result(ProcessNames.system(base) ?? bundle.map(AppPath.appName) ?? base, .system, bundle: bundle, quit: nil)
        }
        if let bundle {
            let owner = owner(of: snapshot, bundle: bundle), isInvisible = owner.map { InvisibleCopy.matches($0, processes) } ?? false
            var app = result(isInvisible ? ProcessNames.invisible(AppPath.appName(bundle)) : AppPath.appName(bundle), .app, bundle: bundle, quit: owner)
            app.isInvisible = isInvisible
            return app
        }
        return result(base, .unknown, host: host(of: snapshot), quit: id)
    }

    /// Safari and every app with web pages in it let a macOS helper play and draw. macOS names that helper after its app,
    /// as in "Safari Graphics and Media". It only counts when exactly one running app fits.
    private func webOwner(of pid: pid_t) -> (bundle: String, main: ProcessIdentity)? {
        guard let helper = apps.app(for: pid)?.name else { return nil }
        let fitting = apps.all().filter { $0.key != pid && !$0.value.name.isEmpty && helper.hasPrefix($0.value.name + " ") }
        let longest = fitting.values.map(\.name.count).max(), best = fitting.filter { $0.value.name.count == longest }
        guard best.count == 1, let (owner, app) = best.first, let path = app.bundlePath.map(ProcessGuard.standardized), let bundle = AppPath.outermostApp(in: path),
              let main = processes.snapshot(of: owner)?.identity else { return nil }
        return (bundle, main)
    }

    /// The processes that started this one, nearest first.
    func ancestors(of pid: pid_t) -> [pid_t] {
        processes.snapshot(of: pid).map { chain(from: $0).dropFirst().map(\.identity.pid) } ?? []
    }

    /// The app's main process: this one, or a parent from the same bundle. macOS itself starts some helpers,
    /// so without such a parent it's the running app from that bundle, but only when there is exactly one.
    private func owner(of start: ProcessSnapshot, bundle: String) -> ProcessIdentity? {
        func isMain(_ app: AppInfo?) -> Bool { app?.bundlePath.map(ProcessGuard.standardized) == bundle }
        // An app that was moved while it runs, such as into the Trash, is still listed at its old place.
        func isMovedMain(_ step: ProcessSnapshot) -> Bool {
            guard let old = apps.app(for: step.identity.pid)?.bundlePath, !AppPath.isNested(old) else { return false }
            return AppPath.baseName((ProcessGuard.standardized(step.identity.executablePath) as NSString).deletingLastPathComponent) == "MacOS"
                && ProcessGuard.standardized(step.identity.executablePath).hasPrefix(bundle + "/Contents/MacOS/")
        }
        // macOS doesn't always list these as an app. Without this, the normal copy would be asked to quit instead.
        func isInvisibleMain(_ step: ProcessSnapshot) -> Bool { AppPath.outermostApp(in: ProcessGuard.standardized(step.identity.executablePath)) == bundle && InvisibleCopy.matches(step.identity, processes) }
        if let parent = chain(from: start).first(where: { isMain(apps.app(for: $0.identity.pid)) || isMovedMain($0) || isInvisibleMain($0) }) { return parent.identity }
        let running = apps.all().filter { isMain($0.value) }.map(\.key)
        return running.count == 1 ? processes.snapshot(of: running[0])?.identity : nil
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
