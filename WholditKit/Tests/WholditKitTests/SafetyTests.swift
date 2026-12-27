import Foundation
import os
import Testing
@testable import WholditKit

final class FakeClock: @unchecked Sendable {
    private let lock = NSLock(); private var t: Duration = .zero
    var now: Duration { lock.withLock { t } }
    func advance(_ d: Duration) { lock.withLock { t += d } }
}

/// The list at the end of docs/SAFETY.md. Signals go to a recorder, never to a real process.
@Suite struct SafetyTests {
    let me: uid_t = 501
    func actions(_ p: FakeProcesses, _ a: FakeApps, _ c: FakeClock = FakeClock()) -> ProcessActions {
        ProcessActions(processes: p, apps: a, guard: ProcessGuard(userID: me, ownPID: 999), now: { c.now })
    }
    static let protectedPaths = [
        "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder", "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock",
        "/usr/libexec/rapportd", "/usr/sbin/cfprefsd", "/sbin/launchd", "/SYSTEM/Library/x", "/System/Applications/../Library/x",
        // By name, wherever they are.
        "/tmp/Finder", "/tmp/Dock", "/tmp/WindowServer", "/tmp/loginwindow", "/tmp/SystemUIServer", "/tmp/ControlCenter", "/tmp/mds",
        "/tmp/mds_stores", "/tmp/backupd", "/tmp/coreaudiod", "/tmp/launchd", "/tmp/diskarbitrationd", "/tmp/finder",
        // Container engines.
        "/Applications/Docker.app/Contents/MacOS/com.docker.backend", "/Applications/OrbStack.app/Contents/MacOS/OrbStack",
        "/opt/homebrew/bin/colima", "/opt/homebrew/bin/limactl",
        // Paths we can't judge.
        "", "relative/tool",
    ]
    @Test(arguments: protectedPaths) func protectedIsRefusedByActionsThemselves(path: String) async {
        let id = identity(path); let apps = FakeApps([id.pid: AppInfo(name: "x", bundlePath: "/x.app", isRegular: true)])
        let a = actions(FakeProcesses([ProcessSnapshot(identity: id, parentPID: 1)]), apps)
        await #expect(throws: ProcessActionError.self) { try await a.askToQuit(id) }
        await #expect(throws: ProcessActionError.self) { try await a.forceQuit(id, userConfirmed: true) }
        #expect(apps.sent.isEmpty)
    }
    @Test(arguments: [0, 1, -1, -4242, 999] as [pid_t]) func specialPIDsAreRefused(pid: pid_t) async {
        let id = identity("/Applications/VLC.app/Contents/MacOS/VLC", pid: pid); let apps = FakeApps()
        let a = actions(FakeProcesses([ProcessSnapshot(identity: id, parentPID: 1)]), apps)
        await #expect(throws: ProcessActionError.self) { try await a.askToQuit(id) }
        #expect(apps.sent.isEmpty)
    }
    @Test(arguments: ["/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app/Contents/MacOS/Safari", "/System/Applications/Preview.app/Contents/MacOS/Preview",
                      "/Applications/VLC.app/Contents/MacOS/VLC", "/System/Volumes/Data/Applications/VLC.app/Contents/MacOS/VLC"])
    func userAppsAreAllowed(path: String) async throws {
        let id = identity(path); let apps = FakeApps([id.pid: AppInfo(name: "x", bundlePath: AppPath.outermostApp(in: path)!, isRegular: true)])
        try await actions(FakeProcesses([ProcessSnapshot(identity: id, parentPID: 1)]), apps).askToQuit(id)
        #expect(apps.sent == [.terminate(id.pid)])
    }
    @Test func symlinkToAProtectedPlaceIsRefused() throws {
        let link = FileManager.default.temporaryDirectory.appendingPathComponent("wholdit-link-\(UUID().uuidString)")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(fileURLWithPath: "/usr/sbin"))
        defer { try? FileManager.default.removeItem(at: link) }
        #expect(ProcessGuard(userID: me, ownPID: 999).refusal(for: identity(link.path + "/lsof")) == .protectedBySystem)
    }
    @Test(arguments: [0, 502] as [uid_t]) func otherUsersAreRefused(uid: uid_t) async {
        let id = identity("/opt/pg/postgres", uid: uid); let apps = FakeApps()
        await #expect(throws: ProcessActionError.refused(.otherUser)) { try await actions(FakeProcesses([ProcessSnapshot(identity: id, parentPID: 1)]), apps).askToQuit(id) }
        #expect(apps.sent.isEmpty)
    }
    @Test func anyChangeInIdentityBlocksTheSignal() async {
        let old = identity("/opt/bin/node")
        for new in [identity("/opt/bin/node", start: 1001), identity("/opt/bin/node", micro: 6), identity("/opt/bin/other"), identity("/opt/bin/node", uid: 502)] {
            let apps = FakeApps()
            await #expect(throws: ProcessActionError.changed) { try await actions(FakeProcesses([ProcessSnapshot(identity: new, parentPID: 1)]), apps).askToQuit(old) }
            #expect(apps.sent.isEmpty)
        }
        let apps = FakeApps()
        await #expect(throws: ProcessActionError.alreadyGone) { try await actions(FakeProcesses([]), apps).askToQuit(old) }
        #expect(apps.sent.isEmpty)
    }
    @Test func forceNeedsAPoliteAttemptTenSecondsAndAConfirmation() async throws {
        let id = identity("/opt/bin/node"); let p = FakeProcesses([ProcessSnapshot(identity: id, parentPID: 1)]); let apps = FakeApps(); let clock = FakeClock()
        let a = actions(p, apps, clock)
        await #expect(throws: ProcessActionError.notAskedFirst) { try await a.forceQuit(id, userConfirmed: true) }
        try await a.askToQuit(id)
        clock.advance(.milliseconds(9_999))
        await #expect(throws: ProcessActionError.tooSoon) { try await a.forceQuit(id, userConfirmed: true) }
        try await a.askToQuit(id) // asking twice must not restart or skip the wait
        clock.advance(.milliseconds(1))
        await #expect(throws: ProcessActionError.notConfirmed) { try await a.forceQuit(id, userConfirmed: false) }
        #expect(apps.sent == [.signal(id.pid, SIGTERM), .signal(id.pid, SIGTERM)])
        try await a.forceQuit(id, userConfirmed: true)
        #expect(apps.sent.last == .signal(id.pid, SIGKILL))
    }
    @Test func aReusedPIDDoesNotInheritThePoliteAttempt() async throws {
        let id = identity("/opt/bin/node"); let next = identity("/opt/bin/node", start: 2000)
        let p = FakeProcesses([ProcessSnapshot(identity: id, parentPID: 1)]); let apps = FakeApps(); let clock = FakeClock(); let a = actions(p, apps, clock)
        try await a.askToQuit(id); clock.advance(.seconds(20)); p.set(id.pid, ProcessSnapshot(identity: next, parentPID: 1))
        await #expect(throws: ProcessActionError.changed) { try await a.forceQuit(id, userConfirmed: true) }
        await #expect(throws: ProcessActionError.notAskedFirst) { try await a.forceQuit(next, userConfirmed: true) }
        #expect(apps.sent == [.signal(id.pid, SIGTERM)])
    }
    @Test func shellsAndAppHelpersAreNotSignalled() async {
        for (path, why) in [("/bin/zsh", Refusal.shell), ("/Applications/Google Chrome.app/Contents/Helpers/H", .partOfApp("Google Chrome"))] {
            let id = identity(path); let apps = FakeApps()
            await #expect(throws: ProcessActionError.refused(why)) { try await actions(FakeProcesses([ProcessSnapshot(identity: id, parentPID: 1)]), apps).askToQuit(id) }
            #expect(apps.sent.isEmpty)
        }
    }
    /// It says yes to the normal request to quit, and goes on running. SIGTERM is still a request, not force.
    @Test func anInvisibleCopyIsAskedInTheWayItListensTo() async throws {
        let path = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", id = identity(path), info = AppInfo(name: "Google Chrome", bundlePath: "/Applications/Google Chrome.app", isRegular: true)
        for listed in [[:], [id.pid: info]] as [[pid_t: AppInfo]] {
            let apps = FakeApps(listed), clock = FakeClock(), p = FakeProcesses([ProcessSnapshot(identity: id, parentPID: 1)], arguments: [id.pid: [path, "--headless=new"]]), a = actions(p, apps, clock)
            await #expect(throws: ProcessActionError.notAskedFirst) { try await a.forceQuit(id, userConfirmed: true) }
            try await a.askToQuit(id)
            await #expect(throws: ProcessActionError.tooSoon) { try await a.forceQuit(id, userConfirmed: true) }
            #expect(apps.sent == [.signal(id.pid, SIGTERM)])
        }
    }
    /// The only test that signals for real, and only a child it started.
    @Test func realChildIsAskedThenGone() async throws {
        let child = Process(); child.executableURL = URL(fileURLWithPath: "/bin/sleep"); child.arguments = ["60"]; try child.run()
        defer { if child.isRunning { child.terminate() } }
        let id = try #require(SystemProcesses().snapshot(of: child.processIdentifier)?.identity)
        #expect(id.executablePath == "/bin/sleep"); #expect(id.userID == getuid())
        let a = ProcessActions()
        try await a.askToQuit(id)
        #expect(await a.waitForExit(id, timeout: .seconds(10)))
    }
}
