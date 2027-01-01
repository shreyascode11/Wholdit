import Foundation
import Testing
@testable import WholditKit

@Suite(.timeLimit(.minutes(1))) @MainActor struct MemoryTests {
    let chrome = "/Applications/Google Chrome.app", steam = "/Applications/Steam.app", mail = "/System/Applications/Mail.app"
    static func sample(_ rows: [(pid_t, String)]) -> CommandOutput { HeatTests.out("Processes: 3 total\nPhysMem: 15G used (2480M wired, 3674M compressor), 263M unused.\n\nPID    MEM  \n" + rows.map { "\($0.0)  \($0.1)  \n" }.joined()) }

    // MARK: Reading

    @Test func oneSampleIsEnough() throws {
        #expect(Top.memory == ["-l", "1", "-stats", "pid,mem"])
        let rows = try #require(Top.parseMemory(try fixture("top-memory.txt"))); #expect(rows.count > 800); #expect(rows.contains { $0.pid == 0 })
        #expect(rows.allSatisfy { $0.bytes >= 0 && $0.bytes < 16 * 1_073_741_824 })
        #expect(Top.parseMemory(Data("PID MEM\n1 0B\n2 640K\n3 1440M\n4 12G\n5* 2M+\n6 3M-\n".utf8))?.map(\.bytes) == [0, 655_360, 1_509_949_440, 12_884_901_888, 2_097_152, 3_145_728])
    }
    @Test func anythingElseIsNoList() {
        for text in ["", "nonsense", "PID MEM\n", "PID %CPU\n1 2.0\n", "PID MEM\n1 2M\nPID MEM\n1 2M\n", "PID MEM\n1 2\n", "PID MEM\n1 M\n", "PID MEM\n1 2X\n", "PID MEM\n1 -2M\n", "PID MEM\n1 2M\nwhat\n", "PID MEM COMMAND\n1 2M x\n"] { #expect(Top.parseMemory(Data(text.utf8)) == nil, "\(text)") }
    }
    /// The numbers of Apple's `DISPATCH_MEMORYPRESSURE_...`. Activity Monitor draws anything else green, and Wholdit must not.
    @Test func onlyThreeNumbersAreAnAnswer() {
        #expect(MemoryPressure(raw: 1) == .normal); #expect(MemoryPressure(raw: 2) == .warning); #expect(MemoryPressure(raw: 4) == .critical)
        for other in [0, 3, 5, 8, 99, .max] as [UInt32] { #expect(MemoryPressure(raw: other) == nil) }
        #expect(MemoryPressure(raw: nil) == nil)
    }

    // MARK: The answer

    func processes() -> FakeProcesses {
        let helper = "\(chrome)/Contents/Frameworks/x/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper"
        return FakeProcesses([snap("\(chrome)/Contents/MacOS/Google Chrome", pid: 50), snap(helper, pid: 51, parent: 50), snap(helper, pid: 52, parent: 50), snap("\(steam)/Contents/MacOS/Steam", pid: 60), snap("\(mail)/Contents/MacOS/Mail", pid: 63), snap("/opt/homebrew/bin/node", pid: 61),
                              snap("/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer", pid: 70, uid: 0)])
    }
    func inspector(_ top: FakeNettop, _ levels: [UInt32?], swap: UInt64? = 0, _ p: FakeProcesses? = nil) -> MemoryInspector {
        let apps = FakeApps([50: AppInfo(name: "Google Chrome", bundlePath: chrome, isRegular: true), 60: AppInfo(name: "Steam", bundlePath: steam, isRegular: true), 63: AppInfo(name: "Mail", bundlePath: mail, isRegular: true)])
        let left = Levels(levels)
        return MemoryInspector(runner: top, resolver: ProcessResolver(processes: p ?? processes(), apps: apps, guard: ProcessGuard(userID: 501, ownPID: 999)), pressure: { left.next() }, swap: { swap })
    }
    let usual = MemoryTests.sample([(50, "400M"), (51, "2000M"), (52, "2310M"), (60, "1900M"), (61, "800M"), (63, "90M"), (70, "552M"), (0, "15M")])
    func look(_ level: UInt32?, _ out: CommandOutput? = nil, swap: UInt64? = 0) async -> MemoryReport { await inspector(FakeNettop([out ?? usual]), [level], swap: swap).look() }
    func headline(_ r: MemoryReport) -> String { Labels.memoryHeadline(.shown(r, nil, note: nil)) }
    func line(_ r: MemoryReport) -> String { Labels.memoryLine(.shown(r, nil, note: nil)) ?? "" }

    @Test func normalIsFineAndNamesNobody() async {
        let r = await look(1); #expect(headline(r) == "Your memory is fine"); #expect(r.uses.isEmpty, "no app, so no Quit button"); #expect(!line(r).contains("swap"))
        let swapped = await look(1, swap: 1_398_000_000); #expect(headline(swapped) == "Your memory is fine"); #expect(line(swapped).contains("swap")); #expect(line(swapped).contains("normal"))
        #expect(await look(1, Self.sample([])).pressure == .normal, "the list isn't needed for that")
    }
    /// 1.3 GB of it were in use on a Mac without any pressure.
    @Test func swapNeverDecidesAnything() async {
        for swap in [nil, 0, 50_000_000_000] as [UInt64?] {
            #expect(await look(1, swap: swap).pressure == .normal)
            for level in [2, 4] as [UInt32] { let r = await look(level, swap: swap); #expect(!(headline(r) + line(r)).lowercased().contains("swap")) }
        }
    }
    @Test func highNamesTheThreeBiggestWithTheirHelpers() async throws {
        let r = await look(2); #expect(headline(r) == "Your memory is getting full")
        #expect(r.uses.map { Labels.memoryName($0) } == ["Google Chrome", "Steam", "Node"]); #expect(r.uses.map { Labels.memorySize($0) } == ["about 4.6 GB", "about 1.9 GB", "about 800 MB"])
        #expect(r.uses.map { $0.quitTarget?.pid } == [50, 60, nil], "a tool belongs to the person who started it")
        #expect(headline(await look(4)) == "Your memory is full")
    }
    @Test func macOSNeverGetsAQuitButton() async throws {
        let r = await look(4, Self.sample([(70, "9000M"), (0, "3000M"), (50, "1M")])); #expect(r.uses.map { Labels.memoryName($0) } == ["Your screen", "macOS itself", "Google Chrome"])
        for use in r.uses.prefix(2) { #expect(use.quitTarget == nil); #expect(Labels.memoryLine(.shown(r, use, note: nil))?.contains("part of macOS") == true) }
    }
    @Test func noAnswerIsNeverFine() async {
        for level in [nil, 0, 3, 77] as [UInt32?] { let r = await look(level, swap: 5); #expect(r.pressure == nil); #expect(headline(r) == "macOS didn't give me an answer"); #expect(r.uses.isEmpty); #expect(!line(r).contains("swap")) }
    }
    @Test func highWithoutAListSaysSo() async {
        for out in [HeatTests.out(""), HeatTests.out("", .timedOut), CommandOutput(outcome: .exited(1), stdout: usual.stdout, stderr: Data())] { let r = await look(2, out); #expect(headline(r) == "Your memory is getting full"); #expect(r.uses.isEmpty); #expect(line(r).contains("didn't show me")); #expect(MemoryState.shown(r, nil, note: nil).mood == .sorry) }
    }
    #if DEBUG
    @Test func noPromisesNoScoresAndNoFear() {
        for sample in MemoryModel.samples() {
            let s = sample.model.state, words = [Labels.memoryHeadline(s), Labels.memoryLine(s), s.note].compactMap { $0 }.joined(separator: " ").lowercased()
            for word in ["clean", "free up", "ram", "%", "percent", "score", "damage", "wear", "harm", "optimi", "boost"] { #expect(words.range(of: "\\b\(NSRegularExpression.escapedPattern(for: word))", options: .regularExpression) == nil, "\(sample.name): \(words)") }
        }
    }
    #endif

    // MARK: The card

    func model(_ top: FakeNettop, _ levels: [UInt32?], _ q: FakeQuitter = FakeQuitter(), old: Span = .seconds(30), on p: FakeProcesses? = nil) -> (memory: MemoryModel, quitter: FakeQuitter) {
        let m = MemoryModel(inspector: inspector(top, levels, p), quitter: q, recheck: .milliseconds(2), tries: 4, staysTrue: old); m.isShown = true; return (m, q)
    }
    func settle(_ m: MemoryModel, until done: (MemoryState) -> Bool) async throws {
        for _ in 0..<800 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(3)) }
        Issue.record("stuck in \(m.state)")
    }
    let after = MemoryTests.sample([(60, "1900M"), (61, "800M"), (70, "552M")])

    @Test func nothingIsReadUnlessAskedAndItEndsWithTheCard() async throws {
        let top = FakeNettop([usual], takes: .seconds(20)), m = model(top, [2]).memory; try await Task.sleep(for: .milliseconds(30)); #expect(top.runs == 0)
        for closes in [{ (m: MemoryModel) in m.reset() }, { $0.isShown = false }] {
            m.isShown = true; m.check(); for _ in 0..<400 where top.running == 0 { try await Task.sleep(for: .milliseconds(2)) }
            closes(m); for _ in 0..<400 where top.running > 0 { try await Task.sleep(for: .milliseconds(2)) }
            #expect(top.running == 0); #expect(m.state.isIdle)
        }
        #expect(top.cancelled == 2); #expect(top.most == 1); #expect(top.arguments == ["/usr/bin/top"] + Top.memory)
    }
    @Test func itGetsOld() async throws {
        let m = model(FakeNettop([usual]), [2], old: .milliseconds(20)).memory; m.check(); try await settle(m) { $0.report?.isOld == true }; #expect(Labels.memoryHeadline(m.state) == "Your memory was getting full")
    }
    /// macOS needs a moment after an app has closed.
    @Test func fineAgainIsOnlySaidWhenMacOSSaysIt() async throws {
        let top = FakeNettop([usual]), (m, q) = model(top, [2, 2, 2, 1]); m.check(); try await settle(m) { !$0.isMeasuring }; #expect(m.quitTarget == nil, "nobody is picked yet"); m.quit(); #expect(q.log.isEmpty)
        m.open(try #require(m.state.report?.uses.first)); #expect(m.quitTarget?.pid == 50); top.then([after]); m.quit(); try await settle(m) { $0.isReleased }
        #expect(q.log == ["ask 50"]); #expect(m.state.mood == .popped); #expect(Labels.memoryHeadline(m.state) == "Your memory is fine again"); #expect(Labels.memoryLine(m.state)?.contains("Google Chrome has closed") == true)
    }
    @Test func stillFullIsSaidAndTheNextOnesAreNamed() async throws {
        let top = FakeNettop([usual]), (m, _) = model(top, [2]); m.check(); try await settle(m) { !$0.isMeasuring }; m.open(try #require(m.state.report?.uses.first)); top.then([after]); m.quit(); try await settle(m) { $0.note != nil }
        #expect(!m.state.isReleased); #expect(m.state.mood != .popped); #expect(m.state.note == "Google Chrome has closed, but that wasn't enough."); #expect(m.state.report?.uses.first?.blocker?.displayName == "Steam")
        let other = FakeNettop([usual]), (n, _) = model(other, [4, 2]); n.check(); try await settle(n) { !$0.isMeasuring }; n.open(try #require(n.state.report?.uses.first)); other.then([after]); n.quit(); try await settle(n) { $0.note != nil }; #expect(n.state.note == "Google Chrome has closed. That helped, but it isn't enough yet."); #expect(n.state.mood != .popped)
    }
    @Test func noAnswerAfterwardsIsNoSuccess() async throws {
        let top = FakeNettop([usual]), (m, _) = model(top, [2, nil]); m.check(); try await settle(m) { !$0.isMeasuring }; m.open(try #require(m.state.report?.uses.first)); top.then([after]); m.quit(); try await settle(m) { $0.note != nil }
        #expect(!m.state.isReleased); #expect(m.state.note == "Google Chrome has closed."); #expect(Labels.memoryHeadline(m.state) == "macOS didn't give me an answer")
    }
    @Test func comingBackIsNoSuccess() async throws {
        let p = processes(), top = FakeNettop([usual]), m = model(top, [2, 1], on: p).memory; m.check(); try await settle(m) { !$0.isMeasuring }; m.open(try #require(m.state.report?.uses.first))
        for pid in [50, 51, 52] as [pid_t] { p.set(pid, nil) }
        p.set(90, ProcessSnapshot(identity: identity("\(chrome)/Contents/MacOS/Google Chrome", pid: 90, start: UInt64(Date().timeIntervalSince1970) + 1), parentPID: 1)); top.then([Self.sample([(90, "60M"), (60, "1900M")])])
        m.quit(); try await settle(m) { $0.note != nil }; #expect(!m.state.isReleased); #expect(m.state.note?.contains("running again") == true)
    }
    @Test func forceComesLastAndOnlyWhenConfirmed() async throws {
        let (m, q) = model(FakeNettop([usual]), [2], FakeQuitter(exitsAfterWaits: 1000)); m.check(); try await settle(m) { !$0.isMeasuring }; m.open(try #require(m.state.report?.uses.first))
        m.forceQuit(userConfirmed: true); #expect(q.log.isEmpty)
        m.quit(); try await settle(m) { $0.waitStage == .canForce }; m.forceQuit(userConfirmed: false); #expect(q.log == ["ask 50"]); m.stopWaiting(); #expect(m.state.waitStage == nil); #expect(m.state.report != nil)
    }
    /// The real list, as if macOS had said "warning".
    @Test func theBiggestOnARealMacAreNamed() async {
        let r = await MemoryInspector(runner: CommandRunner(), resolver: ProcessResolver(), pressure: { 2 }, swap: { nil }).look(); #expect((1...3).contains(r.uses.count)); #expect(r.uses.map(\.bytes) == r.uses.map(\.bytes).sorted(by: >))
        print("biggest:", r.uses.map { "\(Labels.memoryName($0)) \(Labels.memorySize($0))" })
    }
    @Test func aRealMacAnswers() async { let r = await MemoryInspector().look(); #expect(r.pressure != nil); #expect(r.pressure == .normal ? r.uses.isEmpty : r.uses.count <= 3) }
}

/// What macOS says one after another. The last one stays.
private final class Levels: @unchecked Sendable {
    private var left: [UInt32?]
    private let lock = NSLock()
    init(_ all: [UInt32?]) { left = all }
    func next() -> UInt32? { lock.withLock { left.count > 1 ? left.removeFirst() : left[0] } }
}
