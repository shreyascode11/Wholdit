import AppKit
import Foundation
import os
import Testing
@testable import WholditKit

@Suite(.timeLimit(.minutes(1))) @MainActor struct HeatTests {
    let chrome = "/Applications/Google Chrome.app", steam = "/Applications/Steam.app", mail = "/System/Applications/Mail.app"
    static func out(_ text: String, _ outcome: CommandOutput.Outcome = .exited(0)) -> CommandOutput { CommandOutput(outcome: outcome, stdout: Data(text.utf8), stderr: Data()) }
    /// The first sample says 0.0 for everything, as on a real Mac. 100 is one core.
    static func sample(_ rows: [(pid_t, Double)]) -> CommandOutput {
        func table(_ line: (pid_t, Double) -> String) -> String { "Processes: 3 total\nCPU usage: 1.2% user, 3.4% sys, 95.94% idle \n\nPID    %CPU \n" + rows.map { line($0.0, $0.1) + "\n" }.joined() }
        return out(table { p, _ in "\(p)   0.0 " } + table { p, c in "\(p)   \(String(format: "%.1f", c)) " })
    }

    // MARK: Reading

    @Test func onlyTheSecondSampleCounts() throws {
        let busy = try #require(Top.parse(try fixture("top-busy.txt")))
        #expect(busy.count == 819); #expect(busy.first { $0.pid == 32650 }.map { Int(($0.cores * 1000).rounded()) } == 2768); #expect(busy.first { $0.pid == 32649 }.map { Int(($0.cores * 1000).rounded()) } == 922)
        #expect(busy.contains { $0.pid == 0 }, "the core of macOS")
        #expect(Top.parse(try fixture("top-one-sample.txt")) == nil, "one sample says 0.0 for everything, and that isn't quiet")
    }
    @Test func anythingElseIsNoAnswer() {
        let one = "PID    %CPU \n5   1.0 \n"
        for text in ["", "nonsense", one, one + one + one, one + "PID %CPU\n", "PID %CPU COMMAND\n5 1.0 x\nPID %CPU COMMAND\n5 1.0 x\n", one + "PID %CPU\n5 1.0\nwhat\n", one + "PID %CPU\n5 -1.0\n", one + "PID %CPU\n5\n", one + "PID %CPU\nx 1.0\n"] { #expect(Top.parse(Data(text.utf8)) == nil, "\(text)") }
        // The manual says that +, - or * can follow the number. And nobody has tried every language.
        #expect(Top.parse(Data((one + "PID %CPU\n5* 1.5\n6+ 2,5\n7- 0.0\n").utf8))?.map(\.cores) == [0.015, 0.025, 0])
    }
    /// A program called "new⏎77 55.5 kernel_task" looks like two lines. So Wholdit never asks for names.
    @Test func aNameCannotMakeUpALine() throws {
        let text = try fixture("top-names.txt"); #expect(String(decoding: text, as: UTF8.self).contains("\n77 55.5 kern")); #expect(Top.parse(text) == nil)
        #expect(Top.arguments == ["-l", "2", "-s", "5", "-stats", "pid,cpu"])
    }

    // MARK: Who

    let parts = ["/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer", "/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/Metadata.framework/Versions/A/Support/mds", "/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/Metadata.framework/Versions/A/Support/mds_stores", "/System/Library/Frameworks/CoreServices.framework/Frameworks/Metadata.framework/Versions/A/Support/mdworker_shared",
                 "/System/Library/PrivateFrameworks/PhotoAnalysis.framework/Versions/A/Support/photoanalysisd", "/System/Library/PrivateFrameworks/MediaAnalysis.framework/Versions/A/mediaanalysisd", "/System/Library/CoreServices/TimeMachine/backupd", "/usr/libexec/logd", "/Users/me/mds"]
    func processes() -> FakeProcesses {
        let helper = "\(chrome)/Contents/Frameworks/x/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)"
        return FakeProcesses([snap("\(chrome)/Contents/MacOS/Google Chrome", pid: 50), snap(helper, pid: 51, parent: 50), snap(helper, pid: 52, parent: 50), snap("\(steam)/Contents/MacOS/Steam", pid: 60), snap("\(mail)/Contents/MacOS/Mail", pid: 63),
                              snap("/opt/homebrew/bin/node", pid: 61), snap("/opt/x/a tool\nwith two lines", pid: 62)] + parts.enumerated().map { snap($0.element, pid: pid_t(70 + $0.offset), uid: 0) })
    }
    func inspector(_ top: any CommandRunning, busy: Double? = nil, took: TimeInterval = 5.5, warmth: HeatReport.Warmth = .normal, _ p: FakeProcesses? = nil) -> HeatInspector {
        let apps = FakeApps([50: AppInfo(name: "Google Chrome", bundlePath: chrome, isRegular: true), 60: AppInfo(name: "Steam", bundlePath: steam, isRegular: true), 63: AppInfo(name: "Mail", bundlePath: mail, isRegular: true)])
        let clock = OSAllocatedUnfairLock<TimeInterval>(initialState: 0), ticks = OSAllocatedUnfairLock<UInt32>(initialState: 0)
        return HeatInspector(runner: top, resolver: ProcessResolver(processes: p ?? processes(), apps: apps, guard: ProcessGuard(userID: 501, ownPID: 999)), processors: 10,
                             ticks: { guard let busy else { return nil }; return ticks.withLock { n in defer { n += 1000 }; return CPUTicks(busy: UInt32(Double(n) * busy), all: n) } },
                             warmth: { warmth }, clock: { clock.withLock { $0 += took; return $0 } })
    }
    /// `busy` is the whole Mac, from 0 to 1. Without it, everything that works is in the list.
    func look(_ rows: [(pid_t, Double)], busy: Double? = nil, warmth: HeatReport.Warmth = .normal) async -> HeatReport {
        await inspector(FakeNettop([Self.sample(rows)]), busy: busy ?? min(1, rows.reduce(0) { $0 + $1.1 } / 1000), warmth: warmth).look()
    }
    func headline(_ r: HeatReport) -> String { Labels.heatHeadline(.shown(r, nil, note: nil)) }
    func line(_ r: HeatReport) -> String { Labels.heatLine(.shown(r, nil, note: nil)) ?? "" }

    @Test func helpersCountForTheirApp() async throws {
        let r = await look([(51, 120), (60, 90), (52, 180), (50, 30)]), first = try #require(r.leader)
        #expect(r.uses.map { Labels.heatName($0) } == ["Google Chrome", "Steam"]); #expect(abs(first.cores - 3.3) < 0.001); #expect(first.quitTarget?.pid == 50)
        #expect(headline(r) == "Google Chrome is working your Mac the hardest right now"); #expect(line(r) == "It's using about a third of your Mac's processor.")
    }
    @Test func atMostThreeAreShownAndTinyOnesAreNot() async {
        let r = await look([(50, 400), (60, 90), (63, 60), (61, 50), (62, 5)]); #expect(r.uses.count == 3); #expect(r.leader?.blocker?.displayName == "Google Chrome")
        let few = await look([(50, 400), (62, 5)]); #expect(few.uses.count == 1)
    }
    @Test func twoThatAreCloseAreBothNamed() async {
        let r = await look([(50, 200), (60, 180)]); #expect(r.leader == nil)
        #expect(headline(r) == "Google Chrome and Steam are working your Mac the hardest"); #expect(line(r).contains("about a third"))
        #expect(await look([(50, 150), (60, 100)]).leader != nil, "1.5 times is enough")
    }
    @Test func nothingIsEverSaidInPercentOrAboutFans() async {
        for r in [await look([(50, 380)]), await look([(50, 60)]), await look([(50, 200), (60, 180)]), await look([]), await look([(0, 300)], warmth: .hot), await look([(50, 40)], busy: 0.6)] {
            let words = headline(r) + line(r) + (Labels.heatNote(r) ?? "") + r.uses.map { Labels.heatRowDetail($0) }.joined()
            for word in ["%", "percent", "fan", "heating", "is loud"] { #expect(!words.contains(word), "\(words)") }
        }
        #expect([0.04, 0.1, 0.2, 0.25, 0.33, 0.5, 0.66, 0.75, 0.97].map { Labels.heatShare($0) } == ["a small part", "about a tenth", "about a fifth", "about a quarter", "about a third", "about half", "about two thirds", "about three quarters", "almost all"])
    }

    // MARK: The parts of macOS

    @Test func macOSIsPutInPlainWordsAndNeverGetsAQuitButton() async throws {
        for (pid, words) in [(70, "macOS is drawing your screen"), (71, "Spotlight is indexing your files"), (72, "Spotlight is indexing your files"), (73, "Spotlight is indexing your files"), (74, "Photos is looking through your pictures"), (75, "Photos is looking through your pictures"), (76, "Time Machine is backing up"), (77, "logd is working your Mac the hardest right now"), (0, "macOS itself is working your Mac the hardest right now")] as [(pid_t, String)] {
            let r = await look([(pid, 250)]), use = try #require(r.leader)
            #expect(headline(r) == words); #expect(use.quitTarget == nil); #expect(use.blocker?.kind == .system); #expect(line(r).contains("part of macOS"))
            let m = model(FakeNettop([Self.sample([(pid, 250)])]), busy: 0.25), q = m.quitter; m.heat.check(); try await settle(m.heat) { !$0.isMeasuring }; m.heat.quit(); #expect(m.heat.quitTarget == nil); #expect(q.log.isEmpty)
        }
        let all = await look([(71, 90), (72, 90), (73, 90)]); #expect(all.uses.count == 1, "all three are Spotlight"); #expect(all.leader.map { abs($0.cores - 2.7) < 0.001 } == true)
    }
    @Test func anyoneCanNameAProgramMds() async throws {
        let r = await look([(78, 250)]); #expect(r.leader?.service == nil); #expect(!headline(r).contains("Spotlight"))
    }
    /// https://support.apple.com/HT207359: it "responds to conditions that cause your CPU to become too hot" and "does not itself cause those conditions".
    @Test func theCoreOfMacOSCanBeASignAndNotTheCause() async {
        let r = await look([(0, 400)]); #expect(line(r).contains("a sign of the heat and not the cause")); #expect(r.leader?.service == .core)
    }

    // MARK: When the answer isn't simple

    @Test func quietNeedsBothNobodyBusyAndAMacThatRests() async {
        let calm = await look([(50, 40), (70, 9)]); #expect(calm.verdict == .quiet); #expect(headline(calm) == "Your Mac isn't working hard"); #expect(line(calm).contains("graphics chip")); #expect(calm.uses.isEmpty)
        #expect(await look([(50, 50)]).verdict == .leader, "half a core is enough to be named")
        let many = await look([(50, 45), (60, 45), (63, 40), (61, 45), (70, 45)]); #expect(many.verdict == .spread); #expect(headline(many) == "Several things are working at once"); #expect(many.uses.count == 3); #expect(many.leader == nil)
    }
    @Test func aHotMacThatRestsSaysSo() async {
        let r = await look([(50, 10)], warmth: .hot); #expect(headline(r) == "Your Mac is hot, but it isn't working hard"); #expect(line(r).contains("cooling down")); #expect(line(r).contains("can't see"))
        let busy = await look([(50, 300)], warmth: .hot); #expect(Labels.heatNote(busy) == "macOS says that your Mac is hot."); #expect(Labels.heatNote(await look([(50, 300)])) == nil)
        #expect(Labels.heatNote(busy.aged) == nil, "nobody asked again")
    }
    /// Seen on this Mac: 63% busy during a build, and all lines of top together were one core of ten.
    @Test func manyShortProgramsAreNotBlamedOnTheFirstInTheList() async throws {
        let text = String(decoding: try fixture("top-build.txt"), as: UTF8.self).replacingOccurrences(of: "\n32704 ", with: "\n61 ")
        let r = await inspector(FakeNettop([Self.out(text)]), busy: 0.634).look()
        #expect(r.verdict == .hidden); #expect(r.leader == nil); #expect(headline(r) == "I can't see what is working your Mac"); #expect(line(r).contains("macOS doesn't show me which")); #expect(!headline(r).contains("Node"))
        // One is visible, but more than that isn't.
        #expect(await look([(50, 200)], busy: 0.45).verdict == .hidden); #expect(await look([(50, 300)], busy: 0.35).verdict == .leader)
    }
    @Test func realSamplesOfAQuietAndABusyMac() async throws {
        #expect(await inspector(FakeNettop([Self.out(String(decoding: try fixture("top-quiet.txt"), as: UTF8.self))]), busy: 0.1).look().verdict == .quiet)
        let r = await inspector(FakeNettop([Self.out(String(decoding: try fixture("top-busy.txt"), as: UTF8.self).replacingOccurrences(of: "\n32650 ", with: "\n51 "))]), busy: 0.45).look()
        #expect(headline(r) == "Google Chrome is working your Mac the hardest right now"); #expect(line(r).contains("about a quarter"))
    }
    @Test func aMacThatSleptInBetweenIsNoAnswer() async { #expect(await !inspector(FakeNettop([Self.sample([(50, 300)])]), busy: 0.3, took: 900).look().isReliable) }
    @Test func noAnswerIsNotQuiet() async {
        for (reply, busy) in [(Self.out(""), 0.1), (Self.out("", .timedOut), 0.1), (Self.sample([(50, 1)]), nil), (CommandOutput(outcome: .exited(1), stdout: Self.sample([(50, 1)]).stdout, stderr: Data()), 0.1)] as [(CommandOutput, Double?)] {
            let r = await inspector(FakeNettop([reply]), busy: busy).look(); #expect(!r.isReliable); #expect(r.verdict == .failed); #expect(headline(r) == "I couldn't measure your Mac")
        }
    }
    @Test func whatHasClosedInTheMeantimeHasNoName() async throws {
        let r = await look([(4000, 300)]); #expect(r.leader?.blocker == nil); #expect(headline(r) == "Something has just closed")
    }
    @Test func aToolIsNamedButLeftToThePersonWhoStartedIt() async throws {
        let r = await look([(61, 100)]), use = try #require(r.leader); #expect(Labels.heatName(use) == "Node"); #expect(use.quitTarget == nil); #expect(line(r).contains("a tool"))
        let odd = await look([(62, 100)]); #expect(!headline(odd).contains("\n"), "its file has a line break in its name")
    }
    @Test func theCounterOfMacOSStartsAgainAtZero() {
        #expect(CPUTicks.share(from: CPUTicks(busy: .max - 9, all: .max - 99), to: CPUTicks(busy: 20, all: 100)) == 0.15); #expect(CPUTicks.share(from: CPUTicks(busy: 1, all: 1), to: CPUTicks(busy: 1, all: 1)) == nil)
    }

    // MARK: The card

    func model(_ top: FakeNettop, busy: Double = 0.45, _ q: FakeQuitter = FakeQuitter(), old: Span = .seconds(30), on p: FakeProcesses? = nil) -> (heat: HeatModel, quitter: FakeQuitter) {
        let m = HeatModel(inspector: inspector(top, busy: busy, p), quitter: q, recheck: .milliseconds(1), staysTrue: old); m.isShown = true; return (m, q)
    }
    func settle(_ m: HeatModel, until done: (HeatState) -> Bool) async throws {
        for _ in 0..<800 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(3)) }
        Issue.record("stuck in \(m.state)")
    }
    let busy = HeatTests.sample([(51, 350), (60, 60)]), calm = HeatTests.sample([(60, 300), (61, 60)])

    @Test func nothingIsMeasuredUnlessAsked() async throws {
        let top = FakeNettop([busy]), m = model(top).heat; try await Task.sleep(for: .milliseconds(30)); #expect(top.runs == 0)
        m.check(); #expect(Labels.heatHeadline(m.state) == "Watching for 5 seconds…"); try await settle(m) { !$0.isMeasuring }; #expect(top.runs == 1); #expect(m.state.mood == .found)
        try await Task.sleep(for: .milliseconds(30)); #expect(top.runs == 1); #expect(top.arguments == ["/usr/bin/top"] + Top.arguments)
    }
    @Test func closingTheCardOrTheWindowStopsIt() async throws {
        for closes in [{ (m: HeatModel) in m.reset() }, { $0.isShown = false }] {
            let top = FakeNettop([busy], takes: .seconds(20)), m = model(top).heat; m.check()
            for _ in 0..<400 where top.running == 0 { try await Task.sleep(for: .milliseconds(2)) }
            closes(m); for _ in 0..<400 where top.running > 0 { try await Task.sleep(for: .milliseconds(2)) }
            #expect(top.cancelled == 1); #expect(top.running == 0); #expect(m.state.isIdle)
        }
    }
    @Test func onlyOneRunsAtATime() async throws {
        let top = FakeNettop([busy], takes: .milliseconds(20)), m = model(top).heat
        for _ in 0..<6 { m.check(); try await Task.sleep(for: .milliseconds(4)) }
        try await settle(m) { !$0.isMeasuring }; #expect(top.most == 1)
    }
    @Test func itGetsOld() async throws {
        let m = model(FakeNettop([busy]), old: .milliseconds(20)).heat; m.check(); try await settle(m) { $0.report?.isOld == true }
        #expect(Labels.heatHeadline(m.state) == "Google Chrome was working your Mac the hardest"); #expect(Labels.heatLine(m.state)?.contains("a moment ago") == true)
    }
    @Test func quittingIsCheckedWithANewLook() async throws {
        let top = FakeNettop([busy]), (m, q) = model(top); m.check(); try await settle(m) { !$0.isMeasuring }; #expect(m.quitTarget?.pid == 50)
        m.open(try #require(m.state.report?.uses.last)); #expect(m.quitTarget?.pid == 60); m.back(); #expect(m.quitTarget?.pid == 50)
        top.then([calm]); m.quit(); try await settle(m) { $0.isReleased }
        #expect(q.log == ["ask 50"]); #expect(top.runs == 2); #expect(m.state.mood == .popped); #expect(Labels.heatHeadline(m.state) == "Google Chrome has closed"); #expect(Labels.heatLine(m.state) == "Steam is working your Mac the hardest right now.")
    }
    @Test func comingBackIsNoSuccessEvenWhenItRests() async throws {
        // Still working as hard as before.
        let (m, _) = model(FakeNettop([busy])); m.check(); try await settle(m) { !$0.isMeasuring }; m.quit(); try await settle(m) { $0.note != nil }; #expect(!m.state.isReleased); #expect(m.state.mood == .sorry)
        // Opened again, and not busy yet.
        let p = processes(), top = FakeNettop([busy]), n = model(top, on: p).heat; n.check(); try await settle(n) { !$0.isMeasuring }
        for pid in [50, 51, 52] as [pid_t] { p.set(pid, nil) }
        p.set(90, ProcessSnapshot(identity: identity("\(chrome)/Contents/MacOS/Google Chrome", pid: 90, start: UInt64(Date().timeIntervalSince1970) + 1), parentPID: 1))
        top.then([Self.sample([(90, 0.5), (60, 60)])]); n.quit(); try await settle(n) { $0.note != nil }
        #expect(!n.state.isReleased); #expect(n.state.note?.contains("running again") == true); #expect(n.state.mood == .sorry)
        #expect(Labels.heatHeadline(n.state) == "Google Chrome isn't working hard"); #expect(Labels.heatLine(n.state)?.contains("hardly") == true)
    }
    @Test func forceComesLastAndOnlyWhenConfirmed() async throws {
        let (m, q) = model(FakeNettop([busy]), FakeQuitter(exitsAfterWaits: 1000)); m.check(); try await settle(m) { !$0.isMeasuring }
        m.forceQuit(userConfirmed: true); #expect(q.log.isEmpty)
        m.quit(); try await settle(m) { $0.waitStage == .canForce }; m.forceQuit(userConfirmed: false); #expect(q.log == ["ask 50"])
        m.stopWaiting(); #expect(m.state.waitStage == nil); #expect(m.state.report != nil)
    }
    @Test func aRealMacAnswers() async { let r = await HeatInspector().look(); #expect(r.uses.count <= 3); #expect(!r.isReliable || (0...1).contains(r.busy)) }
}

/// Runs only by hand, with an app made for it that keeps three cores busy and ends by itself.
@Suite(.serialized, .timeLimit(.minutes(1)), .enabled(if: ProcessInfo.processInfo.environment["WHOLDIT_BUSY_APP"] != nil)) @MainActor struct LiveHeatTests {
    @Test func aBusyAppIsNamedQuitAndGone() async throws {
        let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["WHOLDIT_BUSY_APP"]!), how = NSWorkspace.OpenConfiguration()
        how.activates = false; how.createsNewApplicationInstance = true
        let pid = try await NSWorkspace.shared.openApplication(at: url, configuration: how).processIdentifier
        try await Task.sleep(for: .seconds(1))
        let m = HeatModel(); m.isShown = true; m.check()
        while m.state.isMeasuring { try await Task.sleep(for: .milliseconds(50)) }
        let use = try #require(m.state.use); #expect(use.quitTarget?.pid == pid, "\(Labels.heatHeadline(m.state))"); #expect((2.4...3.3).contains(use.cores))
        guard m.quitTarget?.pid == pid else { return } // never quit anything else
        m.quit()
        for _ in 0..<400 where !m.state.isReleased && m.state.note == nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(m.state.isReleased); #expect(NSRunningApplication(processIdentifier: pid) == nil); #expect(m.state.report?.uses.contains { $0.quitTarget?.pid == pid } == false)
    }
}
