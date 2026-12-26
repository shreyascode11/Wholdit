import Foundation
import IOKit.pwr_mgt
import os
import Testing
@testable import WholditKit

final class FakePower: PowerReading {
    private let replies: OSAllocatedUnfairLock<[[SleepClaim]?]>
    let never: Bool
    init(_ replies: [[SleepClaim]?], never: Bool = false) { self.replies = .init(initialState: replies); self.never = never }
    func claims() -> [SleepClaim]? { replies.withLock { $0.count > 1 ? $0.removeFirst() : $0[0] } }
    func neverSleeps() async -> Bool { never }
}

@Suite(.timeLimit(.minutes(1))) @MainActor struct SleepTests {
    nonisolated static let now = Date(timeIntervalSince1970: 1_800_000_000)
    let ide = "/Applications/Editor.app", bt = "/usr/sbin/bluetoothd"
    var processes: [ProcessSnapshot] {
        [snap("\(ide)/Contents/MacOS/Electron", pid: 38463), snap("\(ide)/Contents/Frameworks/Helper.app/Contents/MacOS/Helper", pid: 38470, parent: 38463),
         snap("/usr/bin/caffeinate", pid: 10683), snap("/usr/bin/afplay", pid: 10684), snap(bt, pid: 41797, uid: 0),
         snap("/System/Library/CoreServices/powerd.bundle/powerd", pid: 369, uid: 0), snap("/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer", pid: 427, uid: 88)]
    }
    func inspector(_ power: any PowerReading) -> SleepInspector {
        SleepInspector(power: power, resolver: ProcessResolver(processes: FakeProcesses(processes), apps: FakeApps([38463: AppInfo(name: "Editor", bundlePath: ide, isRegular: true)]),
                                                               guard: ProcessGuard(userID: 501, ownPID: 999)), now: { Self.now })
    }
    func claim(_ pid: pid_t, _ what: SleepClaim.What = .mac, sound: Bool = false, days: Double = 5) -> SleepClaim {
        SleepClaim(pid: pid, what: what, usesSound: sound, since: Self.now.addingTimeInterval(-days * 86_400))
    }

    // MARK: Reading

    @Test func readsWhatMacOSReallyReports() throws {
        let raw = try #require(try PropertyListSerialization.propertyList(from: fixture("power-claims.plist"), format: nil) as? [String: [[String: Any]]])
        let claims = SystemPower.claims(in: Dictionary(uniqueKeysWithValues: raw.map { (pid_t($0.key)!, $0.value) }))
        // Not WindowServer (someone is using the Mac) and not powerd (the screen is on): both are always there.
        #expect(Set(claims.map(\.pid)) == [10683, 38463, 41797, 10684])
        #expect(Set(claims.filter { $0.pid == 10683 }.map(\.what)) == [.mac, .screen])
        #expect(claims.first { $0.pid == 10684 }?.usesSound == true, "sound belongs to the app that plays it, not to coreaudiod")
        #expect(claims.filter(\.usesSound).count == 1); #expect(claims.allSatisfy { $0.since != nil })
    }
    /// macOS keeps the Mac awake for two seconds while any app opens. That isn't the app's doing.
    @Test func anAppThatIsOpeningIsNotKeepingTheMacAwake() {
        func claims(_ name: String) -> [SleepClaim] {
            SystemPower.claims(in: [432: [[kIOPMAssertionLevelKey: 255, kIOPMAssertionTypeKey: "PreventUserIdleSystemSleep", "Process Name": "runningboardd", "AssertionOnBehalfOfPID": 38463, kIOPMAssertionNameKey: name]]])
        }
        #expect(claims("app<application.com.example.editor.75175942.75414329(501)>432-684-257240:FBApplicationProcess").isEmpty)
        #expect(claims("app<application.com.example.editor.75175942.75414329(501)>432-684-257240:Finishing a download").map(\.pid) == [38463])
    }
    @Test func readsTheSleepSetting() throws {
        let real = String(decoding: try fixture("pmset.txt"), as: UTF8.self)
        #expect(!SystemPower.neverSleeps(real))
        #expect(SystemPower.neverSleeps(real.replacingOccurrences(of: " sleep                1 ", with: " sleep                0 ")))
        #expect(!SystemPower.neverSleeps(""), "no answer is not a yes")
    }

    // MARK: Naming

    @Test func helpersAndSeveralClaimsAreOneAppLongestFirst() async {
        let r = await inspector(FakePower([[claim(10683, days: 1), claim(38470, .screen, days: 2), claim(38463), claim(41797)]])).look()
        #expect(r.mine.map(\.blocker.displayName) == ["Editor", "caffeinate"]); #expect(r.system.map(\.blocker.displayName) == ["Bluetooth"])
        #expect(r.mine[0].keepsScreenOn); #expect(!r.mine[1].keepsScreenOn)
        #expect(r.mine[0].age == TimeInterval(432_000)); #expect(r.mine[0].blocker.quitTarget?.pid == 38463); #expect(r.system[0].blocker.quitTarget == nil)
        #expect(Labels.sleepRowDetail(r.mine[0]) == "Keeping your Mac and screen awake for 5 days")
    }
    @Test func noAnswerIsNotNobody() async {
        let failed = await inspector(FakePower([nil])).look(), empty = await inspector(FakePower([[]])).look(), never = await inspector(FakePower([[]], never: true)).look()
        #expect(!failed.isReliable); #expect(empty.isReliable)
        #expect(Labels.sleepNote(empty) == nil); #expect(Labels.sleepNote(never) == Labels.neverSleeps); #expect(!failed.isReliable, "the start screen has a row for that")
        #expect(!failed.canSleep); #expect(empty.canSleep); #expect(!never.canSleep)
    }

    // MARK: Fixing

    func settle(_ m: SleepModel, until done: (SleepState) -> Bool) async throws {
        for _ in 0..<600 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(5)) }
        Issue.record("stuck in \(m.state)")
    }
    func open(_ power: FakePower, _ q: FakeQuitter = FakeQuitter()) async throws -> SleepModel {
        let m = SleepModel(inspector: inspector(power), quitter: q, recheck: .milliseconds(5))
        m.refresh(); for _ in 0..<400 where m.report == nil { try await Task.sleep(for: .milliseconds(5)) }
        m.open(try #require(m.report?.mine.first))
        return m
    }

    @Test func quitThenCheckedThenAsleep() async throws {
        let q = FakeQuitter(), m = try await open(FakePower([[claim(38463)], []]), q)
        m.quit(); try await settle(m) { $0.isReleased }
        #expect(q.log == ["ask 38463"]); #expect(m.state.mood == .popped)
        guard case .released(let name, let left) = m.state else { return }
        #expect(name == "Editor"); #expect(Labels.sleepReleased(left) == Labels.canSleepNow)
    }
    @Test func othersThatStillKeepItAwakeAreNamed() async throws {
        let m = try await open(FakePower([[claim(38463), claim(10683, days: 1)], [claim(10683, days: 1)]]))
        m.quit(); try await settle(m) { $0.isReleased }
        guard case .released(_, let left) = m.state else { return }
        #expect(Labels.sleepReleased(left) == "caffeinate is still keeping your Mac awake.")
    }
    @Test func comingBackIsNotSuccess() async throws {
        let m = try await open(FakePower([[claim(38463)], [claim(38463, days: 0)]]))
        m.quit(); try await settle(m) { $0.note != nil }
        #expect(!m.state.isReleased); #expect(m.state.mood == .sorry)
    }
    @Test func noAnswerAfterwardsIsNotSuccess() async throws {
        let m = try await open(FakePower([[claim(38463)], nil]))
        m.quit(); try await settle(m) { $0.note != nil }; #expect(!m.state.isReleased)
    }
    @Test func systemPartsHaveNothingToQuitAndForceComesLast() async throws {
        let q = FakeQuitter(exitsAfterWaits: 1000), m = try await open(FakePower([[claim(38463)]]), q)
        m.forceQuit(userConfirmed: true); #expect(q.log.isEmpty)
        m.quit(); try await settle(m) { $0.waitStage == .canForce }
        m.forceQuit(userConfirmed: false); #expect(q.log == ["ask 38463"])
        m.stopWaiting(); #expect(m.state.waitStage == nil); #expect(!m.state.isIdle)
    }

    /// A real tool that we start ourselves, all the way.
    @Test func aRealClaimIsNamedStoppedAndGone() async throws {
        let tool = Process(); tool.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate"); tool.arguments = ["-d", "-t", "50"]
        try tool.run(); defer { if tool.isRunning { tool.terminate() } }
        let look = SleepInspector(), pid = tool.processIdentifier
        func mine() async -> SleepHolder? { await look.look().mine.first { $0.blocker.processes.contains { $0.pid == pid } } }
        var holder: SleepHolder?
        for _ in 0..<40 where holder == nil { try await Task.sleep(for: .milliseconds(50)); holder = await mine() }
        #expect(holder?.blocker.displayName == "caffeinate"); #expect(holder?.keepsScreenOn == true)
        try await ProcessActions().askToQuit(try #require(holder?.blocker.quitTarget))
        for _ in 0..<40 { if await mine() == nil { break }; try await Task.sleep(for: .milliseconds(50)) }
        #expect(await mine() == nil)
    }
}
