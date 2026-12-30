import Foundation
import os
import Testing
@testable import WholditKit

struct FakeWindows: WindowReading {
    var apps: [pid_t] = []
    var list: [WindowFacts]?
    var screens = [CGRect(x: 0, y: 0, width: 1470, height: 956)]
    var unfinished: [EndedApp] = []
    func openApps() -> [pid_t] { apps }
    func unfinishedApps() -> [EndedApp] { unfinished }
    func windows() -> [WindowFacts]? { list }
    func displays() -> [CGRect] { screens }
}

@Suite(.timeLimit(.minutes(1))) @MainActor struct HiddenTests {
    nonisolated static let now = Date(timeIntervalSince1970: 100_000)
    let chrome = "/Applications/Google Chrome.app", finder = "/System/Library/CoreServices/Finder.app", player = "/System/Applications/QuickTime Player.app"
    var main: String { "\(chrome)/Contents/MacOS/Google Chrome" }
    /// 87563 and 4034 are the two copies of Chrome as they were seen on a real Mac.
    func processes(copyStart: UInt64 = 30_000) -> FakeProcesses {
        FakeProcesses([ProcessSnapshot(identity: identity(main, pid: 87563, start: copyStart), parentPID: 1), ProcessSnapshot(identity: identity(main, pid: 4034, start: 40_000), parentPID: 1),
                       snap("\(chrome)/Contents/Frameworks/X.framework/Helpers/H.app/Contents/MacOS/H", pid: 87586, parent: 87563), snap("\(finder)/Contents/MacOS/Finder", pid: 702),
                       ProcessSnapshot(identity: identity("\(player)/Contents/MacOS/QuickTime Player", pid: 22231, start: 50_000), parentPID: 1),
                       snap("/Applications/Code.app/Contents/Resources/copilot-runtime", pid: 83054), snap("/opt/homebrew/bin/node", pid: 90)],
                      arguments: [87563: [main, "--headless=new", "--remote-debugging-port=9483"], 4034: [main, "--no-startup-window"], 87586: ["H", "--headless=new"], 83054: ["copilot-runtime", "--headless"], 90: ["node", "x.js", "--headless"]])
    }
    var apps: [pid_t: AppInfo] {
        [4034: AppInfo(name: "Google Chrome", bundlePath: chrome, isRegular: true), 702: AppInfo(name: "Finder", bundlePath: finder, isRegular: true), 22231: AppInfo(name: "QuickTime Player", bundlePath: player, isRegular: true)]
    }
    func strip(_ pid: pid_t) -> WindowFacts { WindowFacts(owner: pid, frame: CGRect(x: 0, y: 0, width: 1470, height: 33)) }
    func inspector(_ p: FakeProcesses, _ w: FakeWindows) -> HiddenInspector {
        HiddenInspector(processes: p, windows: w, resolver: ProcessResolver(processes: p, apps: FakeApps(apps), guard: ProcessGuard(userID: 501, ownPID: 999)), now: { Self.now })
    }
    var usual: FakeWindows { FakeWindows(apps: [702, 4034, 22231], list: [strip(702), strip(4034), strip(4034), strip(22231)]) }

    // MARK: Finding

    @Test func bothCopiesAreListedAndEachIsClosedByItself() async {
        let r = await inspector(processes(), usual).look()
        #expect(r.isReliable); #expect(r.apps.map(\.blocker.displayName) == ["Invisible Google Chrome", "Google Chrome", "QuickTime Player"])
        #expect(r.apps.map(\.blocker.quitTarget?.pid) == [87563, 4034, 22231], "and never Finder, a helper, or a tool with the same word in its arguments")
        #expect(r.apps.map(\.blocker.isInvisible) == [true, false, false]); #expect(r.apps[0].age == 70_000)
    }
    @Test func anythingThatMayBeAWindowCounts() async {
        var w = usual
        for frame in [CGRect(x: 9, y: 61, width: 1200, height: 800), CGRect(x: 0, y: 0, width: 300, height: 33), CGRect(x: 0, y: 100, width: 1470, height: 33), CGRect(x: 0, y: 0, width: 1470, height: 956), .infinite] {
            w.list = [strip(4034), WindowFacts(owner: 4034, frame: frame), strip(22231)]
            #expect(await inspector(processes(), w).look().apps.map(\.blocker.quitTarget?.pid) == [87563, 22231], "\(frame)")
        }
    }
    /// As seen in Notes, Mail and a test app with nothing but a text field.
    @Test func theHelpersOfATextFieldAreNoWindow() async {
        var w = usual
        let helpers = [500, 64].map { WindowFacts(owner: 4034, frame: CGRect(x: 0, y: 456, width: $0, height: $0)) }
        w.list = (w.list ?? []) + helpers
        #expect(await inspector(processes(), w).look().apps.count == 3)
        for other in [WindowFacts(owner: 4034, frame: helpers[0].frame, isOnScreen: true), WindowFacts(owner: 4034, frame: CGRect(x: 200, y: 200, width: 500, height: 500))] {
            w.list = usual.list! + [other]
            #expect(await inspector(processes(), w).look().apps.map(\.blocker.quitTarget?.pid) == [87563, 22231])
        }
    }
    /// macOS had closed Preview by itself, and went on listing it as an open app.
    let preview = EndedApp(pid: 86901, name: "Preview", bundlePath: "/System/Applications/Preview.app", openedAt: Date(timeIntervalSince1970: 60_000))
    @Test func anAppThatMacOSClosedIsListedByItself() async {
        var w = usual
        w.unfinished = [preview, EndedApp(pid: 4034, name: "Google Chrome", bundlePath: chrome, openedAt: nil)]
        let r = await inspector(processes(), w).look()
        #expect(r.ended == [preview], "Chrome is still there, so it's only opening"); #expect(r.apps.count == 3, "there is nothing to quit")
        #expect(Labels.hiddenHeadline(r) == Labels.hidden); #expect(Labels.hiddenHeadline(HiddenReport(apps: [], isReliable: true, ended: [preview])) == "It only looks open")
        #expect(Labels.hiddenEnded(r) == "macOS closed Preview by itself. The Dock still shows it as open. To clear that, I open it out of sight and quit it again.")
    }
    /// Seen on a real Mac: asking the dead entry to quit says `true` and changes nothing. Opening the app and quitting it works.
    @Test func aDotIsRemovedByOpeningTheAppOutOfSightAndQuittingThatCopy() async {
        let path = "/System/Applications/Preview.app", program = path + "/Contents/MacOS/Preview", info = [77: AppInfo(name: "Preview", bundlePath: path, isRegular: true)] as [pid_t: AppInfo]
        func actions(_ p: FakeProcesses, _ a: FakeApps) -> ProcessActions { ProcessActions(processes: p, apps: a, guard: ProcessGuard(userID: 501, ownPID: 999), now: { .zero }) }
        let p = processes(), apps = FakeApps(info, listed: [preview], onOpen: { p.set(77, snap(program, pid: 77)); return 77 }, onTerminate: { p.set($0, nil) })
        #expect(await actions(p, apps).removeDot(preview)); #expect(apps.sent == [.open(path), .terminate(77)]); #expect(!apps.isListed(preview))

        let running = FakeProcesses([snap(program, pid: 77)]), second = FakeApps(info, listed: [preview], onOpen: { 77 })
        #expect(await !actions(running, second).removeDot(preview)); #expect(second.sent.isEmpty, "another copy is in use")
        let again = FakeProcesses([snap(program, pid: 86901)]), same = FakeApps(listed: [preview], onOpen: { 86901 })
        #expect(await !actions(again, same).removeDot(preview)); #expect(same.sent.isEmpty, "it isn't gone")
        let q = processes(), used = FakeApps(info, listed: [preview], front: 77, onOpen: { q.set(77, snap(program, pid: 77)); return 77 })
        #expect(await !actions(q, used).removeDot(preview)); #expect(used.sent == [.open(path)], "the user went to it, so it stays open")
        let broken = FakeApps(listed: [preview])
        #expect(await !actions(processes(), broken).removeDot(preview)); #expect(broken.sent == [.open(path)], "it didn't open")
        let other = FakeApps()
        #expect(await actions(processes(), other).removeDot(preview)); #expect(other.sent.isEmpty, "nothing to do")
    }
    @Test func aDotThatBelongsToARunningCopyIsNotListed() async {
        var w = usual
        w.unfinished = [EndedApp(pid: 86901, name: "Google Chrome", bundlePath: chrome, openedAt: nil)]
        #expect(await inspector(processes(), w).look().ended.isEmpty)
    }
    @Test func aRemovedDotLeavesTheListAndAStubbornOneIsExplained() async throws {
        let safari = EndedApp(pid: 51222, name: "Safari", bundlePath: "/Applications/Safari.app", openedAt: nil)
        var w = usual
        w.unfinished = [preview, safari]
        let q = FakeQuitter(stubborn: [safari]), m = HiddenModel(inspector: inspector(processes(), w), quitter: q, recheck: .milliseconds(5))
        m.refresh(); for _ in 0..<400 where m.report == nil { try await Task.sleep(for: .milliseconds(5)) }
        m.removeDots(try #require(m.report?.ended)); #expect(m.isRemovingDots)
        for _ in 0..<400 where m.isRemovingDots { try await Task.sleep(for: .milliseconds(5)) }
        #expect(m.report?.ended == [safari]); #expect(m.stubborn == [safari]); #expect(q.log == ["dot 86901", "dot 51222"])
        #expect(Labels.dotStays(m.stubborn) == "macOS keeps showing Safari. Open it, then quit it yourself, and the dot goes away.")
    }
    @Test func menusOnASecondDisplayAreNoWindow() async {
        var w = usual
        w.screens.append(CGRect(x: 1470, y: -200, width: 2560, height: 1440))
        w.list?.append(WindowFacts(owner: 4034, frame: CGRect(x: 1470, y: -200, width: 2560, height: 25)))
        #expect(await inspector(processes(), w).look().apps.count == 3)
    }
    @Test func noAnswerIsNotNothing() async {
        for list in [nil, []] as [[WindowFacts]?] {
            let r = await inspector(processes(), FakeWindows(apps: [4034], list: list)).look()
            #expect(!r.isReliable); #expect(r.apps.map(\.blocker.quitTarget?.pid) == [87563], "without the list of windows, no app may be called windowless")
            #expect(Labels.hiddenLine(r) != Labels.noneHidden)
        }
    }
    @Test func aCopyThatJustStartedIsLeftAlone() async {
        #expect(await inspector(processes(copyStart: 99_950), usual).look().apps.first?.blocker.quitTarget?.pid == 4034)
    }
    @Test func onlyTheRealWordCounts() {
        for yes in ["--headless", "--headless=new", "--headless=old", "-headless"] { #expect(InvisibleCopy.isFlag(yes)) }
        for no in ["--headless=false", "--headless-mode", "headless", "", "=", "--user-data-dir=/x/--headless"] { #expect(!InvisibleCopy.isFlag(no)) }
    }
    /// Two copies of one app must never become one entry, or one button would close the wrong one.
    @Test func aPortNamesTheCopyThatHoldsIt() throws {
        let b = BlockerBuilder(resolver: ProcessResolver(processes: processes(), apps: FakeApps(apps), guard: ProcessGuard(userID: 501, ownPID: 999)))
            .blockers(from: [87586, 4034].map { OpenFileProcess(pid: $0, command: "", user: "", files: []) }, port: 9483)
        #expect(b.map(\.quitTarget?.pid) == [87563, 4034]); #expect(b.map(\.canBeShown) == [false, true])
        let port = PortHolder(blocker: try #require(b.first), advice: .quit, startedAt: nil, age: 1)
        #expect(Labels.explain(port) == "Only this copy closes, not the normal Google Chrome."); #expect(!Labels.waiting(port, .mayBeSaving).contains("window"))
    }

    // MARK: Closing

    func settle(_ m: HiddenModel, until done: (HiddenState) -> Bool) async throws {
        for _ in 0..<600 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(5)) }
        Issue.record("stuck in \(m.state)")
    }
    func open(_ p: FakeProcesses, _ q: any ProcessQuitting, at index: Int = 0) async throws -> HiddenModel {
        let m = HiddenModel(inspector: inspector(p, usual), quitter: q, recheck: .milliseconds(5))
        m.refresh(); for _ in 0..<400 where m.report == nil { try await Task.sleep(for: .milliseconds(5)) }
        m.open(try #require(m.report?.apps[index]))
        return m
    }
    @Test func quittingTheCopyLeavesTheNormalOne() async throws {
        let q = FakeQuitter(), p = processes(), m = try await open(p, q)
        p.set(87563, nil); m.quit(); try await settle(m) { $0.isClosed }
        #expect(q.log == ["ask 87563"]); #expect(m.state.mood == .popped); #expect(m.report?.apps.map(\.blocker.quitTarget?.pid) == [4034, 22231])
    }
    @Test func aNewCopyIsNotSuccess() async throws {
        let p = processes(), q = StartsAgain(p, identity(main, pid: 87563, start: 99_999)), m = try await open(p, q)
        m.quit(); try await settle(m) { $0.note != nil }
        #expect(!m.state.isClosed); #expect(m.state.mood == .sorry); #expect(q.asked.withLock { $0 } == 1, "it isn't closed again by itself")
        guard case .shown(let new, _) = m.state else { return }
        #expect(new.blocker.quitTarget?.startSeconds == 99_999, "the button is about the new one")
    }
    @Test func forceComesOnlyAfterWaiting() async throws {
        let q = FakeQuitter(exitsAfterWaits: 1000), m = try await open(processes(), q)
        m.forceQuit(userConfirmed: true); #expect(q.log.isEmpty)
        m.quit(); try await settle(m) { $0.waitStage == .canForce }
        m.forceQuit(userConfirmed: false); #expect(q.log == ["ask 87563"])
        m.stopWaiting(); #expect(m.state.waitStage == nil); #expect(!m.state.isIdle)
    }
    @Test func aRefusalIsNotSuccess() async throws {
        let m = try await open(processes(), FakeQuitter(error: .requestNotSent))
        m.quit(); try await settle(m) { $0.note != nil }; #expect(!m.state.isClosed)
    }

    // MARK: For real

    /// An app that the test makes and starts itself: found in the real list of programs, asked to close, and gone.
    @Test func aRealInvisibleCopyIsFoundAndClosed() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("wholdit-\(UUID().uuidString)"), app = folder.appendingPathComponent("WholditTest.app/Contents/MacOS")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // A program of our own that waits for its input. macOS stops copies of its own programs, and tells the user that "WholditTest" is damaged.
        let source = folder.appendingPathComponent("wait.c"), compiler = Process()
        try Data("#include <unistd.h>\nint main(void) { char c; write(1, \"!\", 1); while (read(0, &c, 1) > 0) {} return 0; }\n".utf8).write(to: source)
        compiler.executableURL = URL(fileURLWithPath: "/usr/bin/cc"); compiler.arguments = ["-o", app.appendingPathComponent("WholditTest").path, source.path]
        try compiler.run(); compiler.waitUntilExit(); try #require(compiler.terminationStatus == 0)
        let copy = Process(); copy.executableURL = app.appendingPathComponent("WholditTest"); copy.arguments = ["-", "--headless"]; copy.standardInput = Pipe()
        let output = Pipe(); copy.standardOutput = output
        try copy.run(); defer { if copy.isRunning { copy.terminate() } }
        // macOS checks a new program before it lets it start. When it's gone before that is done, that looks like a damaged one, too.
        try #require(output.fileHandleForReading.readData(ofLength: 1).count == 1, "macOS didn't let it start")
        let found = try #require(HiddenInspector().invisibleCopies()?.first { $0.blocker.quitTarget?.pid == copy.processIdentifier })
        #expect(found.blocker.displayName == "Invisible WholditTest"); #expect(copy.isRunning, "macOS has stopped it")
        let id = try #require(found.blocker.quitTarget), actions = ProcessActions()
        try await actions.askToQuit(id)
        #expect(await actions.waitForExit(id, timeout: .seconds(10)))
        #expect(HiddenInspector().invisibleCopies()?.contains { $0.blocker.quitTarget == id } == false)
    }
}

/// Closes, and something starts the next one at once.
final class StartsAgain: ProcessQuitting {
    func removeDot(_ app: EndedApp) async -> Bool { true }
    let processes: FakeProcesses, next: ProcessIdentity
    let asked = OSAllocatedUnfairLock(initialState: 0)
    init(_ p: FakeProcesses, _ next: ProcessIdentity) { processes = p; self.next = next }
    func askToQuit(_ id: ProcessIdentity) async throws { asked.withLock { $0 += 1 }; processes.set(id.pid, ProcessSnapshot(identity: next, parentPID: 1)) }
    func forceQuit(_ id: ProcessIdentity, userConfirmed: Bool) async throws {}
    func waitForExit(_ id: ProcessIdentity, timeout: Span) async -> Bool { true }
    func show(_ id: ProcessIdentity) async -> Bool { true }
}
