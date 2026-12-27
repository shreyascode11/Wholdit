import Foundation
import os
import Testing
@testable import WholditKit

final class FakeSensorLog: SensorLogReading {
    private let replies: OSAllocatedUnfairLock<[[SensorEntry]?]>
    init(_ replies: [[SensorEntry]?]) { self.replies = .init(initialState: replies) }
    func entries() async -> [SensorEntry]? { replies.withLock { $0.count > 1 ? $0.removeFirst() : $0[0] } }
}

@Suite(.timeLimit(.minutes(1))) @MainActor struct SensorTests {
    nonisolated static let now = Date(timeIntervalSince1970: 1_800_000_000)
    let chat = "/Applications/Chat.app", booth = "/Applications/Booth.app"
    var processes: [ProcessSnapshot] {
        [snap(SensorInspector.controlCenter, pid: 698), snap("\(chat)/Contents/MacOS/Chat", pid: 50), snap("\(booth)/Contents/MacOS/Booth", pid: 60), snap("\(booth)/Contents/MacOS/Booth", pid: 61)]
    }
    func inspector(_ log: any SensorLogReading, camera: Bool? = nil, now: Date = SensorTests.now) -> SensorInspector {
        let apps = FakeApps([50: AppInfo(name: "Chat", bundlePath: chat, isRegular: true), 60: AppInfo(name: "Booth", bundlePath: booth, isRegular: true), 61: AppInfo(name: "Booth", bundlePath: booth, isRegular: true)])
        var i = SensorInspector(log: log, cameraIsOn: { camera }, resolver: ProcessResolver(processes: FakeProcesses(processes), apps: apps, guard: ProcessGuard(userID: 501, ownPID: 999)),
                                running: { ["com.example.chat": [50]][$0] ?? [] }, findApp: { [booth] in $0 == "com.example.booth" ? booth : nil }, now: { now })
        i.pause = .milliseconds(1)
        return i
    }
    func entry(_ ago: TimeInterval, _ uses: [(Sensor, String)], writer: pid_t = 698) -> SensorEntry {
        SensorEntry(date: Self.now.addingTimeInterval(-ago), writer: writer, uses: Set(uses.map { .init(sensor: $0.0, app: $0.1) }))
    }
    func look(_ entries: [SensorEntry]?, camera: Bool? = nil) async -> SensorReport { await inspector(FakeSensorLog([entries]), camera: camera).look() }

    // MARK: Reading

    @Test func readsWhatMacOSReallyWrites() throws {
        let entries = SensorLog.parse(try fixture("sensor-log.ndjson")), chat = "com.example.chat"
        #expect(entries.count == 10); #expect(entries.allSatisfy { $0.writer == 698 })
        #expect(entries[0].uses == [.init(sensor: .microphone, app: chat)])
        #expect(entries[1].uses == [.init(sensor: .microphone, app: chat), .init(sensor: .camera, app: chat)])
        #expect(entries[5].uses.isEmpty); #expect(entries[6].uses == [.init(sensor: .screen, app: "com.example.recorder")])
        #expect(entries[8].uses.isEmpty, "the location has no dot")
        #expect(SensorLog.parse(Data("log: Could not open\n".utf8)).isEmpty)
    }
    /// The whole call from the real log: during it, a minute after it, and an hour after it.
    @Test func aRealCallFromStartToEnd() throws {
        let entries = SensorLog.parse(try fixture("sensor-log.ndjson")), start = entries[1].date, end = entries[5].date
        let during = inspector(FakeSensorLog([nil]), now: start.addingTimeInterval(600)).report(entries.filter { $0.date <= start })
        #expect(during.uses.count == 1); #expect(during.uses[0].sensors == [.camera, .microphone]); #expect(during.uses[0].isOn)
        #expect(Labels.sensorHeadline(during.uses[0]) == "Chat is using your camera and microphone"); #expect(Labels.sensorRowDetail(during.uses[0]) == "Using your camera and microphone for 10 minutes")
        let after = inspector(FakeSensorLog([nil]), now: end.addingTimeInterval(70)).report(entries.filter { $0.date <= end })
        #expect(after.on.isEmpty); #expect(after.uses.count == 1, "off and on again within a moment is one call")
        #expect(after.uses.first.map(Labels.sensorRowDetail) == "Used your camera and microphone until 1 minute ago")
        #expect(inspector(FakeSensorLog([nil]), now: end.addingTimeInterval(3600)).report(entries).uses.isEmpty)
    }
    /// Later looks only ask for what is new, and don't lose a long call.
    @Test func theLogIsReadOnceAndThenOnlyTheEnd() async throws {
        let data = try fixture("sensor-log.ndjson"), asked = OSAllocatedUnfairLock<[String]>(initialState: []), clock = OSAllocatedUnfairLock(initialState: SensorLog.parse(data)[9].date)
        let log = SensorLog(runner: FakeRunner { _, a in
            asked.withLock { $0.append(a[2]) }
            return CommandOutput(outcome: .exited(0), stdout: asked.withLock { $0.count } == 1 ? data : Data(), stderr: Data())
        }, now: { clock.withLock { $0 } })
        #expect(await log.entries()?.count == 10)
        clock.withLock { $0 += 30 }
        #expect(await log.entries()?.count == 10); #expect(asked.withLock { $0 } == ["1440m", "2m"])
    }

    // MARK: Naming

    @Test func theCameraKnowsBest() async {
        let stale = [entry(500, [(.camera, "com.example.chat"), (.microphone, "com.example.chat")])]
        #expect(await look(stale, camera: false).on.map(\.sensors) == [[.microphone]])
        #expect(await look(stale, camera: true).on.map(\.sensors) == [[.camera, .microphone]])
        let unknown = await look([entry(500, [])], camera: true)
        #expect(unknown.on.count == 1); #expect(unknown.on[0].blocker == nil); #expect(Labels.sensorHeadline(unknown.on[0]) == "Your camera is on")
        #expect(Labels.sensorRowDetail(unknown.on[0]) == "macOS doesn't say for which app")
        #expect(await look(nil, camera: true).on.count == 1, "also without the log")
    }
    @Test func theLogMayBeAMomentLate() async {
        let r = await inspector(FakeSensorLog([[entry(9, [])], [entry(9, []), entry(0, [(.camera, "com.example.chat")])]]), camera: true).look()
        #expect(r.on.map(\.blocker?.displayName) == ["Chat"])
    }
    @Test func whatAnotherControlCenterWroteIsOld() async {
        let r = await look([entry(500, [(.microphone, "com.example.chat")], writer: 77)])
        #expect(r.uses.isEmpty); #expect(!r.isReliable, "so it doesn't say that nobody listens")
        #expect(await look([SensorEntry(date: Date(timeIntervalSince1970: 900), writer: 698, uses: [.init(sensor: .microphone, app: "com.example.chat")])]).uses.isEmpty, "the same number, but from before it started")
    }
    @Test func noAnswerIsNotNobody() async {
        let failed = await look(nil), nobody = await look([entry(500, [])], camera: false)
        #expect(!failed.isReliable); #expect(nobody.isReliable)
        #expect(Labels.sensorsLine(nobody)?.hasPrefix("Nobody.") == true); #expect(Labels.sensorsLine(failed)?.contains("Nobody") == false)
    }
    /// macOS writes nothing until the first change. Then "nobody" is only true when nothing before it can be missing.
    @Test func afterAStartOfTheMacNoLinesMeanNobody() async {
        func empty(hours: Double, seen: Bool = true, log: [SensorEntry]? = []) -> Bool {
            let base = inspector(FakeSensorLog([log]))
            var i = SensorInspector(log: base.log, cameraIsOn: { false }, resolver: base.resolver, running: { $0 == "com.apple.controlcenter" ? [698] : [] }, findApp: { _ in nil }, now: { Date(timeIntervalSince1970: 1000 + hours * 3600) })
            i.writesItDown = seen
            return i.report(log).isReliable
        }
        #expect(empty(hours: 1)); #expect(!empty(hours: 25), "older than what was read"); #expect(!empty(hours: 1, seen: false), "a macOS that nobody has looked at"); #expect(!empty(hours: 1, log: nil))
    }
    /// macOS takes a few thousandths of a second for a screenshot.
    @Test func aScreenshotIsNoNews() async {
        #expect(await look([entry(20.006, [(.screen, "com.apple.systemuiserver")]), entry(20, [])]).uses.isEmpty)
    }
    @Test func withSeveralCopiesNothingCanBeQuit() async {
        var i = inspector(FakeSensorLog([[entry(9, [(.camera, "com.example.booth")])]]))
        i = SensorInspector(log: i.log, cameraIsOn: { true }, resolver: i.resolver, running: { _ in [60, 61] }, findApp: i.findApp, now: i.now)
        let two = await i.look(); #expect(two.on.first?.blocker?.displayName == "Booth"); #expect(two.on.first?.blocker?.quitTarget == nil)
        let gone = await look([entry(9, [(.camera, "com.example.booth")])]) // it isn't running any more
        #expect(gone.on.first?.blocker?.displayName == "Booth"); #expect(gone.on.first?.blocker?.quitTarget == nil)
        let strange = await look([entry(9, [(.camera, "com.example.other")])])
        #expect(strange.on.first?.blocker?.displayName == "com.example.other"); #expect(strange.on.first?.blocker?.quitTarget == nil)
    }

    // MARK: Fixing

    func open(_ log: [[SensorEntry]?], _ camera: Bool? = nil, _ q: FakeQuitter = FakeQuitter()) async throws -> SensorModel {
        let m = SensorModel(inspector: inspector(FakeSensorLog(log), camera: camera), quitter: q, recheck: .milliseconds(5))
        m.refresh(); for _ in 0..<400 where m.report == nil { try await Task.sleep(for: .milliseconds(5)) }
        m.open(try #require(m.report?.on.first))
        return m
    }
    func settle(_ m: SensorModel, until done: (SensorState) -> Bool) async throws {
        for _ in 0..<600 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(5)) }
        Issue.record("stuck in \(m.state)")
    }
    var on: SensorEntry { entry(300, [(.camera, "com.example.chat")]) }

    @Test func quitThenCheckedThenOff() async throws {
        let q = FakeQuitter(), m = try await open([[on], [on, entry(0, [])]], nil, q)
        m.quit(); try await settle(m) { $0.isReleased }
        #expect(q.log == ["ask 50"]); #expect(m.state.mood == .popped); #expect(Labels.announcement(m.state) == "Chat has closed. Your camera is off.")
    }
    @Test func someoneElseWhoStillUsesItIsNamed() async throws {
        let m = try await open([[on], [on, entry(0, [(.camera, "com.example.booth")])]])
        m.quit(); try await settle(m) { $0.isReleased }
        #expect(Labels.announcement(m.state) == "Chat has closed. Booth is still using your camera.")
    }
    @Test func comingBackOrNoAnswerIsNotSuccess() async throws {
        for second in [[on], nil] {
            let m = try await open([[on], second])
            m.quit(); try await settle(m) { $0.note != nil }
            #expect(!m.state.isReleased); #expect(m.state.mood == .sorry)
        }
    }
    @Test func forceComesLastAndOnlyWhenConfirmed() async throws {
        let q = FakeQuitter(exitsAfterWaits: 1000), m = try await open([[on]], nil, q)
        m.forceQuit(userConfirmed: true); #expect(q.log.isEmpty)
        m.quit(); try await settle(m) { $0.waitStage == .canForce }
        m.forceQuit(userConfirmed: false); #expect(q.log == ["ask 50"])
        m.stopWaiting(); #expect(m.state.waitStage == nil); #expect(!m.state.isIdle)
    }
    /// Asks this Mac whether a camera is on, without using one.
    @Test func askingARealMacDoesNotFail() async { _ = Cameras.isOn(); _ = await SensorInspector().look() }
}
