import Darwin
import Foundation

public enum ProcessActionError: Error, Hashable, Sendable {
    case refused(Refusal)
    /// The PID now belongs to something else. Scan again.
    case changed
    case alreadyGone
    case notAskedFirst
    case tooSoon
    case notConfirmed
    case requestNotSent
}

protocol ProcessQuitting: Sendable {
    func askToQuit(_ id: ProcessIdentity) async throws
    func forceQuit(_ id: ProcessIdentity, userConfirmed: Bool) async throws
    func waitForExit(_ id: ProcessIdentity, timeout: Span) async -> Bool
    func show(_ id: ProcessIdentity) async -> Bool
    /// `true` when macOS doesn't list it as open any more.
    func removeDot(_ app: EndedApp) async -> Bool
}

public enum WaitStage: Sendable, Hashable { case asked, mayBeSaving, canForce }

extension ProcessQuitting {
    /// Waits for as long as it takes. The first two stages add up to the ten seconds that a force quit needs.
    /// `false` when `show` says nobody is interested any more.
    @MainActor func waitThroughStages(_ id: ProcessIdentity, show: @MainActor (WaitStage) -> Bool) async -> Bool {
        if await waitForExit(id, timeout: .seconds(3)) { return true }
        guard show(.mayBeSaving) else { return false }
        if await waitForExit(id, timeout: .seconds(8)) { return true }
        while show(.canForce) { if await waitForExit(id, timeout: .seconds(5)) { return true } }
        return false
    }
}

/// The only way Wholdit ends anything. Ask, wait, then force, and every step checks who it is talking to.
public actor ProcessActions: ProcessQuitting {
    public static let waitBeforeForce: Span = .seconds(10)

    private let processes: any ProcessInspecting
    private let apps: any AppControlling
    private let safety: ProcessGuard
    private let now: @Sendable () -> Span
    private var askedAt: [ProcessIdentity: Span] = [:]

    public init() {
        let start = Moment.now
        self.init(processes: SystemProcesses(), apps: RunningApps(), guard: ProcessGuard(), now: { Moment.now - start })
    }
    init(processes: any ProcessInspecting, apps: any AppControlling, guard safety: ProcessGuard, now: @escaping @Sendable () -> Span) {
        self.processes = processes; self.apps = apps; self.safety = safety; self.now = now
    }

    /// Returning means the request was sent, not that it worked. Use `waitForExit`.
    public func askToQuit(_ id: ProcessIdentity) throws {
        let isApp = try check(id)
        guard isApp ? apps.terminate(id.pid) : apps.signal(id.pid, SIGTERM) else { throw ProcessActionError.requestNotSent }
        if askedAt[id] == nil { askedAt[id] = now() }
    }

    public func forceQuit(_ id: ProcessIdentity, userConfirmed: Bool) throws {
        let isApp = try check(id)
        guard let asked = askedAt[id] else { throw ProcessActionError.notAskedFirst }
        guard now() - asked >= Self.waitBeforeForce else { throw ProcessActionError.tooSoon }
        guard userConfirmed else { throw ProcessActionError.notConfirmed }
        guard isApp ? apps.forceTerminate(id.pid) : apps.signal(id.pid, SIGKILL) else { throw ProcessActionError.requestNotSent }
    }

    /// Brings an app to the front.
    public func show(_ id: ProcessIdentity) -> Bool {
        processes.snapshot(of: id.pid)?.identity == id && apps.activate(id.pid)
    }

    /// For an app that macOS closed and still lists as open. Asking that entry to quit does nothing, because nobody is there to answer.
    /// So the app is opened out of sight, and that copy is asked to quit. It is never forced.
    public func removeDot(_ app: EndedApp) async -> Bool {
        guard apps.isListed(app) else { return true }
        // With a program, the dot is right, and it may be the user's.
        guard let path = app.bundlePath, processes.snapshot(of: app.pid) == nil, !apps.running(bundlePath: path).contains(where: { processes.snapshot(of: $0) != nil }),
              let pid = await apps.openOutOfSight(path), let id = processes.snapshot(of: pid)?.identity, !apps.isFront(pid),
              (try? askToQuit(id)) != nil, await waitForExit(id, timeout: .seconds(5)) else { return false }
        for _ in 0..<30 where apps.isListed(app) { guard (try? await Task.sleep(for: .milliseconds(100))) != nil else { return false } }
        return !apps.isListed(app)
    }

    /// `true` only when that exact process is gone.
    public func waitForExit(_ id: ProcessIdentity, timeout: Span) async -> Bool {
        let end = now() + timeout
        while processes.snapshot(of: id.pid)?.identity == id {
            guard now() < end, (try? await Task.sleep(for: .milliseconds(100))) != nil else { return false }
        }
        return true
    }

    /// Throws unless `id` may be signalled right now. Returns whether to talk to it as an app.
    private func check(_ id: ProcessIdentity) throws -> Bool {
        if let refusal = safety.refusal(for: id) { throw ProcessActionError.refused(refusal) }
        if ContainerTunnel.matches(id, processes) { throw ProcessActionError.refused(.containerEngine) }
        if ProcessNames.isShell(id.executablePath) { throw ProcessActionError.refused(.shell) }
        let bundle = AppPath.outermostApp(in: id.executablePath)
        let app = apps.app(for: id.pid)
        let isInvisible = InvisibleCopy.matches(id, processes)
        let isMainApp = !isInvisible && app.map { !($0.bundlePath.map(AppPath.isNested) ?? false) } ?? false
        if !isMainApp, !isInvisible, let bundle, ProcessNames.devTool(id.executablePath) == nil {
            throw ProcessActionError.refused(.partOfApp(AppPath.appName(bundle)))
        }
        // Last, so nothing comes between this and the signal.
        guard let current = processes.snapshot(of: id.pid)?.identity else { throw ProcessActionError.alreadyGone }
        guard current == id else { throw ProcessActionError.changed }
        return isMainApp
    }
}
