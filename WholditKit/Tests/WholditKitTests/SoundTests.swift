import Foundation
import os
import Testing
@testable import WholditKit

final class FakeHearing: SoundHearing {
    let sounds: [HeardSound], listeningSince: Date?
    private let news = OSAllocatedUnfairLock<(@Sendable () -> Void)?>(initialState: nil)
    func tell() { news.withLock { $0 }?() }
    init(_ sounds: [HeardSound], since: Date?) { self.sounds = sounds; listeningSince = since }
    func start(_ onNews: @escaping @Sendable () -> Void) { news.withLock { $0 = onNews } }
    func heard() -> [HeardSound] { sounds }
}
struct FakeSoundLog: SoundLogReading { let reply: [LoggedSound]?; func sounds() async -> [LoggedSound]? { reply } }
/// Slow, as the real one is, and counts how often it was asked.
final class SlowSoundLog: SoundLogReading {
    private let count = OSAllocatedUnfairLock(initialState: 0)
    var reads: Int { count.withLock { $0 } }
    func sounds() async -> [LoggedSound]? { count.withLock { $0 += 1 }; try? await Task.sleep(for: .milliseconds(60)); return [LoggedSound(date: SoundTests.now, pid: 10, name: "Player")] }
}

@Suite(.timeLimit(.minutes(1))) struct SoundTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let helper = "/usr/sbin/systemsoundserverd", siri = "/System/Library/PrivateFrameworks/CoreSpeech.framework/corespeechd"
    static let processes = [snap("/Applications/Player.app/Contents/MacOS/Player", pid: 10), snap("/Applications/Player.app/Contents/Helpers/Audio", pid: 11, parent: 10),
                            snap("/usr/bin/afplay", pid: 12), snap(helper, pid: 13), snap(siri, pid: 14)]
    static let resolver = ProcessResolver(processes: FakeProcesses(processes), apps: FakeApps([10: AppInfo(name: "Player", bundlePath: "/Applications/Player.app", isRegular: true)]),
                                          guard: ProcessGuard(userID: 501, ownPID: 999))
    func ago(_ s: TimeInterval) -> Date { Self.now.addingTimeInterval(-s) }
    func heard(_ pid: pid_t, _ start: TimeInterval, _ end: TimeInterval?) -> HeardSound { HeardSound(process: Self.resolver.resolve(pid), start: ago(start), end: end.map(ago)) }
    func look(_ sounds: [HeardSound] = [], _ log: [LoggedSound]? = [], since: TimeInterval? = 9999) -> SoundReport {
        SoundInspector(hearing: FakeHearing(sounds, since: since.map(ago)), log: FakeSoundLog(reply: log), resolver: Self.resolver,
                       findApp: { $0 == "com.example.mail" ? "/Applications/Post.app" : nil }, ownPID: 999, now: { Self.now }).report(log)
    }
    func names(_ r: SoundReport) -> [String] { r.makers.map(Labels.soundName) }

    // MARK: Reading the log

    @Test func readsWhoAskedForAShortSound() throws {
        let sounds = SoundLog.parse(try fixture("sound-log.ndjson"))
        #expect(sounds.map(\.name).filter { $0 == "osascript" }.count == 3)
        #expect(sounds.contains { $0.name == "screencapture" })
        let notifications = sounds.compactMap(\.notification)
        #expect(notifications == Array(repeating: .init(app: "com.apple.ScriptEditor2"), count: 3))
    }
    /// One line from the sample, with other words in it.
    private func shown(_ app: String, how: String = #"as banner (["badge", "sound", "alert"])"#, at time: String) throws -> String {
        let all = String(decoding: try fixture("sound-log.ndjson"), as: UTF8.self).split(separator: "\n")
        let real = try #require(all.first { $0.contains("as banner") })
        var d = try #require(try JSONSerialization.jsonObject(with: Data(real.utf8)) as? [String: Any]), m = try #require(d["eventMessage"] as? String)
        m = m.replacingOccurrences(of: "com.apple.ScriptEditor2", with: app).replacingOccurrences(of: #"as banner (["badge", "sound", "alert"])"#, with: how)
        d["eventMessage"] = m; d["timestamp"] = "2026-12-26 10:00:\(time)+0530"
        return String(decoding: try JSONSerialization.data(withJSONObject: d), as: UTF8.self)
    }
    private func ding(at time: String) throws -> String {
        let all = String(decoding: try fixture("sound-log.ndjson"), as: UTF8.self).split(separator: "\n")
        let real = try #require(all.first { $0.contains("(NotificationCent)") })
        var d = try #require(try JSONSerialization.jsonObject(with: Data(real.utf8)) as? [String: Any])
        d["timestamp"] = "2026-12-26 10:00:\(time)+0530"
        return String(decoding: try JSONSerialization.data(withJSONObject: d), as: UTF8.self)
    }
    private func app(_ lines: [String]) throws -> String? { try #require(SoundLog.parse(Data(lines.joined(separator: "\n").utf8)).last?.notification).app }

    @Test func aNotificationIsNamedOnlyWhenItIsClear() throws {
        let ding = try ding(at: "05.100000")
        #expect(try app([shown("com.example.a", at: "05.080000"), ding]) == "com.example.a")
        #expect(try app([shown("_SYSTEM_CENTER_:com.example.a", at: "05.080000"), ding]) == "com.example.a")
        #expect(try app([shown("com.example.a", at: "05.070000"), shown("com.example.b", at: "05.080000"), ding]) == nil, "two at once")
        #expect(try app([shown("com.example.a", at: "03.000000"), ding]) == nil, "too long ago")
        #expect(try app([shown("com.example.a", how: #"as none (["badge", "sound", "alert"])"#, at: "05.080000"), ding]) == nil, "it never appeared")
        #expect(try app([shown("com.example.a", how: #"as banner (["badge", "alert"])"#, at: "05.080000"), ding]) == nil, "it was silent")
        #expect(try app([shown("com.example.a&x=1", at: "05.080000"), ding]) == nil, "not a bundle ID")
        #expect(SoundLog.parse(Data("not json\n{}\n".utf8)).isEmpty)
    }
    @Test func aRefusedLogIsNotAnEmptyLog() async {
        func log(_ outcome: CommandOutput.Outcome) -> SoundLog {
            SoundLog(runner: FakeRunner { tool, arguments in
                #expect(tool.path == "/usr/bin/log"); #expect(arguments.prefix(3) == ["show", "--last", "2m"])
                return CommandOutput(outcome: outcome, stdout: Data(), stderr: Data())
            })
        }
        #expect(await log(.exited(0)).sounds() == []); #expect(await log(.exited(77)).sounds() == nil); #expect(await log(.timedOut).sounds() == nil)
    }

    // MARK: Naming

    @Test func namesTheAppAndNotItsHelper() {
        let r = look([heard(11, 50, 40), heard(10, 90, 80), heard(12, 5, nil)])
        #expect(names(r) == ["afplay", "Player"]); #expect(r.makers[0].isPlaying); #expect(r.makers[1].age == TimeInterval(40)); #expect(r.makers[1].showTarget?.pid == 10)
        #expect(Labels.soundDetail(r.makers[0]) == "Using the speakers now"); #expect(Labels.soundDetail(r.makers[1]) == "Used the speakers just now")
    }
    /// Names and paths as macOS 27.2 gives them.
    @Test func webHelpersBelongToTheAppTheyAreNamedAfter() {
        let gpu = "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.GPU.xpc/Contents/MacOS/com.apple.WebKit.GPU"
        func name(_ helper: String, _ others: [pid_t: AppInfo]) -> (String?, pid_t?) {
            let table = FakeProcesses([snap(gpu, pid: 20)] + others.keys.map { snap("/Applications/\($0).app/Contents/MacOS/x", pid: $0) })
            let apps = others.merging([20: AppInfo(name: helper, bundlePath: "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.GPU.xpc", isRegular: false)]) { a, _ in a }
            let p = ProcessResolver(processes: table, apps: FakeApps(apps), guard: ProcessGuard(userID: 501, ownPID: 999)).resolve(20)
            return (p?.displayName, p?.quitTarget?.pid)
        }
        func app(_ n: String, _ path: String? = nil) -> AppInfo { AppInfo(name: n, bundlePath: path ?? "/Applications/\(n).app", isRegular: true) }
        #expect(name("MyWeb Graphics and Media", [30: app("MyWeb"), 31: app("Other")]) == ("MyWeb", 30))
        #expect(name("My Web Two Graphics and Media", [30: app("My Web"), 31: app("My Web Two")]) == ("My Web Two", 31), "the longer name fits better")
        #expect(name("MyWeb Graphics and Media", [30: app("MyWeb"), 31: app("MyWeb", "/Users/x/MyWeb.app")]) == ("A web page", nil), "two fit")
        #expect(name("MyWebber Graphics and Media", [30: app("MyWeb")]) == ("A web page", nil), "only looks similar")
    }
    @Test func siriListeningIsNotASound() { #expect(look([heard(14, 5, nil)]).makers.isEmpty) }
    @Test func aBeepIsNamedFromTheLogOrNotAtAll() {
        let beep = heard(13, 30, 29), old = ago(30)
        #expect(names(look([beep], [LoggedSound(date: old, pid: 10, name: "Player")])) == ["Player"])
        for log in [nil, []] as [[LoggedSound]?] { let r = look([beep], log); #expect(names(r) == ["A short sound"]); #expect(Labels.soundDetail(r.makers[0]) == "Just now. macOS doesn't say whose") }
    }
    /// The owner closed Photo Booth and still saw it twice: once for its shutter, once for the speakers.
    @Test func whatHasClosedIsNotListed() throws {
        let table = FakeProcesses(Self.processes), apps = FakeApps([10: AppInfo(name: "Player", bundlePath: "/Applications/Player.app", isRegular: true)])
        let resolver = ProcessResolver(processes: table, apps: apps, guard: ProcessGuard(userID: 501, ownPID: 999))
        let sounds = [heard(10, 50, 40), heard(12, 5, 2), HeardSound(process: nil, start: ago(5), end: ago(4))], log = [LoggedSound(date: ago(30), pid: 10, name: "Player"), LoggedSound(date: ago(20), pid: 77, name: "osascript")]
        func now() -> SoundReport { SoundInspector(hearing: FakeHearing(sounds, since: ago(9999)), log: FakeSoundLog(reply: log), resolver: resolver, findApp: { _ in nil }, ownPID: 999, now: { Self.now }).report(log) }
        #expect(names(now()) == ["afplay", "Player", "Player"])
        table.set(12, nil); #expect(names(now()) == ["Player", "Player"], "a tool that has finished")
        table.set(10, nil); #expect(now().makers.isEmpty, "an app that was quit"); #expect(now().isReliable)
        table.set(10, ProcessSnapshot(identity: ProcessIdentity(pid: 10, startSeconds: 1_799_999_999, startMicroseconds: 0, executablePath: "/Applications/Player.app/Contents/MacOS/Player", userID: 501), parentPID: 1))
        #expect(now().makers.isEmpty, "opened again, and quiet since then")
    }
    /// Browsers and others end the helper that played, and stay open themselves.
    @Test func anAppStaysListedWhenOnlyItsHelperHasEnded() {
        let table = FakeProcesses(Self.processes), apps = FakeApps([10: AppInfo(name: "Player", bundlePath: "/Applications/Player.app", isRegular: true)]), sound = heard(11, 50, 40)
        table.set(11, nil)
        let i = SoundInspector(hearing: FakeHearing([sound], since: nil), log: FakeSoundLog(reply: nil), resolver: ProcessResolver(processes: table, apps: apps, guard: ProcessGuard(userID: 501, ownPID: 999)), findApp: { _ in nil }, ownPID: 999, now: { Self.now })
        #expect(names(i.report([])) == ["Player"])
    }
    /// The process table starts everything at second 1000, long before `now`. A sound from before that belongs to someone else.
    @Test func aReusedNumberIsNotTheMaker() {
        let early = Date(timeIntervalSince1970: 900)
        let r = SoundInspector(hearing: FakeHearing([], since: nil), log: FakeSoundLog(reply: nil), resolver: Self.resolver, findApp: { _ in nil }, ownPID: 999, now: { early })
            .report([LoggedSound(date: early, pid: 10, name: "Older")])
        #expect(r.makers.isEmpty)
    }
    @Test func notificationsLeadToTheirSettings() throws {
        func note(_ app: String?) -> LoggedSound { LoggedSound(date: ago(100), pid: 5, name: "NotificationCent", notification: .init(app: app)) }
        let m = look([], [note("com.example.mail")]).makers[0]
        #expect(Labels.soundName(m) == "Post"); #expect(Labels.soundDetail(m) == "Notification, 1 minute ago")
        #expect(SoundModel.settings(for: m)?.absoluteString == "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=com.example.mail")
        for app in [nil, "com.example.gone"] { let u = look([], [note(app)]).makers[0]; #expect(Labels.soundName(u) == "A notification"); #expect(u.notificationApp == nil); #expect(SoundModel.settings(for: u) == nil) }
    }
    @Test func ownAndOldSoundsAreLeftOut() { #expect(look([heard(10, 900, 130), heard(12, 131, 130)], [LoggedSound(date: ago(20), pid: 999, name: "Wholdit"), LoggedSound(date: ago(130), pid: 10, name: "Player")]).makers.isEmpty) }
    @Test func anEmptyListSaysHowSureItIs() {
        #expect(look().coversEverything); #expect(!look(since: 60).coversEverything)
        #expect(!look([], nil, since: nil).isReliable); #expect(look([heard(10, 9, 8)]).isReliable)
    }

    /// A log that didn't answer once says nothing about what it said before.
    @Test @MainActor func aSilentLogDoesNotEraseWhatIsKnown() async throws {
        final class Flaky: SoundLogReading {
            let count = OSAllocatedUnfairLock(initialState: 0)
            func sounds() async -> [LoggedSound]? { count.withLock { $0 += 1; return $0 } == 1 ? [LoggedSound(date: SoundTests.now, pid: 10, name: "Player")] : nil }
        }
        let log = Flaky()
        let m = SoundModel(inspector: SoundInspector(hearing: FakeHearing([], since: ago(9999)), log: log, resolver: Self.resolver, findApp: { _ in nil }, ownPID: 999, now: { Self.now }), browser: FakeTabs([]), quitter: FakeQuitter(), pause: .zero, tick: .milliseconds(1))
        m.refresh(); for _ in 0..<400 where m.report == nil { try await Task.sleep(for: .milliseconds(5)) }
        m.refresh(); for _ in 0..<400 where log.count.withLock({ $0 }) < 2 { try await Task.sleep(for: .milliseconds(5)) }
        try await Task.sleep(for: .milliseconds(50)); #expect(m.report?.makers.count == 1)
    }

    /// One beep brings several bits of news. Starting over each time would delay the answer, for as long as anything plays.
    @Test @MainActor func steadyNewsDoesNotDelayTheAnswer() async throws {
        let hearing = FakeHearing([], since: ago(9999)), log = SlowSoundLog()
        let m = SoundModel(inspector: SoundInspector(hearing: hearing, log: log, resolver: Self.resolver, findApp: { _ in nil }, ownPID: 999, now: { Self.now }), browser: FakeTabs([]), quitter: FakeQuitter(), pause: .milliseconds(20), tick: .milliseconds(1))
        m.start(); hearing.tell(); try await Task.sleep(for: .milliseconds(50)); #expect(log.reads == 0, "nobody is looking")
        m.isShown = true
        for _ in 0..<400 where m.report == nil { hearing.tell(); try await Task.sleep(for: .milliseconds(10)) }
        #expect(m.report?.makers.count == 1)
        for _ in 0..<400 where log.reads < 2 { try await Task.sleep(for: .milliseconds(10)) }
        #expect((2...3).contains(log.reads), "looks once more for the news that came meanwhile, not once for each")
    }

    // MARK: The real thing

    /// Plays a silent file of its own and expects to hear itself.
    @Test func hearsARealProgram() async throws {
        let watcher = SoundWatcher(); watcher.start {}
        for _ in 0..<40 where watcher.listeningSince == nil { try await Task.sleep(for: .milliseconds(50)) }
        guard watcher.listeningSince != nil else { return } // no sound system, as on a build server
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("wholdit-\(UUID()).wav"); defer { try? FileManager.default.removeItem(at: file) }
        let count: UInt32 = 44_100
        func le(_ n: UInt32, _ bytes: Int = 4) -> Data { withUnsafeBytes(of: n.littleEndian) { Data($0.prefix(bytes)) } }
        var wave = Data("RIFF".utf8); wave += le(36 + count); wave += Data("WAVEfmt ".utf8)
        for (n, bytes) in [(16, 4), (1, 2), (1, 2), (44_100, 4), (88_200, 4), (2, 2), (16, 2)] as [(UInt32, Int)] { wave += le(n, bytes) }
        wave += Data("data".utf8); wave += le(count); wave += Data(count: Int(count))
        try wave.write(to: file)
        let out = try await CommandRunner().run(URL(fileURLWithPath: "/usr/bin/afplay"), [file.path], timeout: .seconds(10))
        guard out.outcome == .exited(0) else { return } // nothing to play on
        for _ in 0..<40 where !watcher.heard().contains(where: { $0.end != nil && $0.process?.displayName == "afplay" }) { try await Task.sleep(for: .milliseconds(50)) }
        #expect(watcher.heard().contains { $0.end != nil && $0.process?.displayName == "afplay" })
        let mine = watcher.heard().filter { $0.process?.displayName == "afplay" && $0.end != nil }
        let list = SoundInspector(hearing: FakeHearing(mine, since: nil), log: FakeSoundLog(reply: nil), resolver: ProcessResolver(), findApp: { _ in nil }, ownPID: getpid()).report([])
        #expect(list.makers.isEmpty, "it has finished, so it isn't listed")
    }
}
