import Foundation
import os
@testable import WholditKit

func fixture(_ name: String) throws -> Data {
    let url = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/\(name)")
    return try Data(contentsOf: url)
}

func identity(_ path: String, pid: pid_t = 4242, start: UInt64 = 1000, micro: UInt64 = 5, uid: uid_t = 501) -> ProcessIdentity {
    ProcessIdentity(pid: pid, startSeconds: start, startMicroseconds: micro, executablePath: path, userID: uid)
}

final class FakeProcesses: ProcessInspecting {
    private let table: OSAllocatedUnfairLock<[pid_t: ProcessSnapshot]>
    private let argumentTable: [pid_t: [String]]
    init(_ snapshots: [ProcessSnapshot], arguments: [pid_t: [String]] = [:]) {
        argumentTable = arguments
        table = .init(initialState: Dictionary(uniqueKeysWithValues: snapshots.map { ($0.identity.pid, $0) }))
    }
    func snapshot(of pid: pid_t) -> ProcessSnapshot? { table.withLock { $0[pid] } }
    func arguments(of pid: pid_t) -> [String] { argumentTable[pid] ?? [] }
    func all() -> [pid_t] { table.withLock { $0.keys.sorted() } }
    func set(_ pid: pid_t, _ s: ProcessSnapshot?) { table.withLock { $0[pid] = s } }
}

func snap(_ path: String, pid: pid_t, parent: pid_t = 1, uid: uid_t = 501) -> ProcessSnapshot {
    ProcessSnapshot(identity: identity(path, pid: pid, uid: uid), parentPID: parent)
}

/// Records what would have been sent. Never touches a real process.
final class FakeApps: AppControlling {
    enum Sent: Equatable { case terminate(pid_t), forceTerminate(pid_t), signal(pid_t, Int32), open(String) }
    let apps: [pid_t: AppInfo]
    private let listed: OSAllocatedUnfairLock<[EndedApp]>
    private let log = OSAllocatedUnfairLock<[Sent]>(initialState: [])
    /// What happens when an app is opened or asked to quit.
    private let onOpen: @Sendable () -> pid_t?, onTerminate: @Sendable (pid_t) -> Void, front: pid_t?
    init(_ apps: [pid_t: AppInfo] = [:], listed: [EndedApp] = [], front: pid_t? = nil, onOpen: @escaping @Sendable () -> pid_t? = { nil }, onTerminate: @escaping @Sendable (pid_t) -> Void = { _ in }) {
        self.apps = apps; self.listed = OSAllocatedUnfairLock(initialState: listed); self.front = front; self.onOpen = onOpen; self.onTerminate = onTerminate
    }
    /// As on a real Mac: the new copy takes the place of the one that is gone.
    func openOutOfSight(_ bundlePath: String) async -> pid_t? { log.withLock { $0.append(.open(bundlePath)) }; let pid = onOpen(); if pid != nil { listed.withLock { $0.removeAll { $0.bundlePath == bundlePath } } }; return pid }
    func isFront(_ pid: pid_t) -> Bool { front == pid }
    func isListed(_ app: EndedApp) -> Bool { listed.withLock { $0.contains(app) } }
    var sent: [Sent] { log.withLock { $0 } }
    func app(for pid: pid_t) -> AppInfo? { apps[pid] }
    func all() -> [pid_t: AppInfo] { apps }
    func running(bundlePath: String) -> [pid_t] { apps.filter { $0.value.bundlePath == bundlePath }.map(\.key) }
    func terminate(_ pid: pid_t) -> Bool { log.withLock { $0.append(.terminate(pid)) }; onTerminate(pid); return true }
    func forceTerminate(_ pid: pid_t) -> Bool { log.withLock { $0.append(.forceTerminate(pid)) }; return true }
    func activate(_ pid: pid_t) -> Bool { false }
    func signal(_ pid: pid_t, _ number: Int32) -> Bool { log.withLock { $0.append(.signal(pid, number)) }; return true }
}

struct FakeRunner: CommandRunning {
    var reply: @Sendable (URL, [String]) -> CommandOutput
    func run(_ executable: URL, _ arguments: [String], timeout: Span) async throws -> CommandOutput { reply(executable, arguments) }
}
