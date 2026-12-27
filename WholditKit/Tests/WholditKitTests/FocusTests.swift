import Foundation
import os
import Testing
@testable import WholditKit

/// Gives the readings in order: at the start, a moment later, and at the end. Then from the front again.
final class FakeInput: InputReading {
    private let queue: OSAllocatedUnfairLock<[InputTimes]>
    init(_ readings: [InputTimes]) { queue = .init(initialState: readings) }
    func now() -> InputTimes { queue.withLock { let first = $0.removeFirst(); $0.append(first); return first } }
}

@Suite(.timeLimit(.minutes(1))) @MainActor struct FocusTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    let zoom = "/Applications/Zoom.app", pages = "/Applications/Pages.app", alert = "/System/Library/CoreServices/UserNotificationCenter.app"

    /// Nothing was touched for a minute, unless a test says so. Seconds before the app came forward.
    func input(click: TimeInterval = 60, key: TimeInterval = 60, modifier: TimeInterval = 60, any: TimeInterval = 60, keysAfter: UInt32 = 0) -> [InputTimes] {
        func reading(_ later: TimeInterval, _ keys: UInt32) -> InputTimes { InputTimes(click: click + later, key: key + later, modifier: modifier + later, any: min(any, click, key, modifier) + later, keyCount: 100 + keys) }
        return [reading(0, 0), reading(FocusRules.settle, 0), reading(FocusRules.settle + FocusRules.typing, keysAfter)]
    }
    func verdict(_ r: [InputTimes], appAge: TimeInterval = 5000, space: Bool = false) -> FocusRules.Verdict? {
        FocusRules.verdict(start: r[0], early: r[1], late: r[2], appAge: appAge, spaceChanged: space)
    }

    // MARK: Who did it

    @Test func withoutAnyInputItCameByItself() {
        #expect(verdict(input()) == .byItself)
        #expect(verdict(input(any: 0)) == .byItself, "moving the pointer brings nothing forward")
    }
    @Test func aClickOrAShortcutBeforeItMeansTheUserDidIt() {
        #expect(verdict(input(click: 0.1)) == nil); #expect(verdict(input(click: 2.9)) == nil, "slow apps follow a click late")
        #expect(verdict(input(modifier: 0.1)) == nil, "Command-Tab"); #expect(verdict(input(key: 0.1)) == nil, "Return in Spotlight")
        #expect(verdict(input(click: -0.3)) == nil, "a click that came right after it may hide one before")
    }
    /// macOS dates and counts input up to half a second wrong.
    @Test func inputThatIsCountedLateStillCounts() {
        var r = input(); r[1].click = 0.4; r[2].click = 1.4
        #expect(verdict(r) == nil)
    }
    @Test func typingOnMeansBeingInterrupted() {
        #expect(verdict(input(key: 0.2, keysAfter: 5)) == .whileTyping)
        #expect(verdict(input(key: 0.2, keysAfter: 2)) == nil); #expect(verdict(input(click: 1, key: 0.2, keysAfter: 5)) == nil)
        var startsLater = input(key: 0.2, keysAfter: 5); startsLater[0].key = 60
        #expect(verdict(startsLater) == nil, "the typing began after it")
    }
    @Test func anAppThatIsStillOpeningWasProbablyOpenedByTheUser() {
        #expect(verdict(input(click: 10), appAge: 9) == nil); #expect(verdict(input(key: 0.2, keysAfter: 5), appAge: 9) == nil)
        #expect(verdict(input(), appAge: 9) == .byItself); #expect(verdict(input(click: 10), appAge: 40) == .byItself)
    }
    @Test func aSwipeToAnotherDesktopIsTheUser() {
        #expect(verdict(input(any: 0.2), space: true) == nil); #expect(verdict(input(), space: true) == .byItself)
    }

    // MARK: Remembering

    var processes: [ProcessSnapshot] {
        [snap("\(zoom)/Contents/MacOS/Zoom", pid: 50), snap("\(pages)/Contents/MacOS/Pages", pid: 60), snap("\(alert)/Contents/MacOS/UserNotificationCenter", pid: 70),
         snap("/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow", pid: 80), snap("/Applications/Wholdit.app/Contents/MacOS/Wholdit", pid: 999)]
    }
    func model(_ readings: [InputTimes]? = nil, _ quitter: FakeQuitter = FakeQuitter(), clock: OSAllocatedUnfairLock<Date> = .init(initialState: now)) -> (FocusModel, FakeProcesses) {
        let fake = FakeProcesses(processes)
        let apps = FakeApps([50: AppInfo(name: "Zoom", bundlePath: zoom, isRegular: true), 60: AppInfo(name: "Pages", bundlePath: pages, isRegular: true)])
        return (FocusModel(input: FakeInput(readings ?? input()), processes: fake, resolver: ProcessResolver(processes: fake, apps: apps, guard: ProcessGuard(userID: 501, ownPID: 999)),
                           quitter: quitter, ownPID: 999, pace: 0.001, now: { clock.withLock { $0 } }), fake)
    }

    @Test func itIsNamedAndCounted() async {
        let clock = OSAllocatedUnfairLock(initialState: Self.now), (m, _) = model(clock: clock)
        await m.cameForward(60)?.value; await m.cameForward(50)?.value
        #expect(m.jumps.map(\.blocker.displayName) == ["Zoom", "Pages"]); #expect(m.jumps[0].blocker.quitTarget?.pid == 50)
        #expect(Labels.focusRowDetail(m.jumps[0]) == "Jumped to the front just now")
        clock.withLock { $0 += 540 }
        await m.cameForward(60)?.value
        #expect(m.jumps.map(\.count) == [2, 1]); #expect(Labels.focusRowDetail(m.jumps[1]) == "Jumped to the front 9 minutes ago")
        #expect(Labels.focusRowDetail(m.jumps[0]) == "Jumped to the front twice, just now"); #expect(!Labels.focusExplain(m.jumps[0]).contains("Once")); #expect(Labels.focusExplain(m.jumps[1]).contains("Once"))
        clock.withLock { $0 += 1800 }
        m.updateAges(); #expect(m.jumps.map(\.blocker.displayName) == ["Pages"], "once, and long ago, needs no attention")
        clock.withLock { $0 += 1300 }
        m.updateAges(); #expect(m.jumps.isEmpty, "only the last hour")
    }
    @Test func anAppThatClosedLeavesTheListSoonButIsStillCounted() async {
        let clock = OSAllocatedUnfairLock(initialState: Self.now), (m, p) = model(clock: clock), zoom = p.snapshot(of: 50)
        await m.cameForward(50)?.value
        p.set(50, nil); clock.withLock { $0 += 119 }
        m.updateAges(); #expect(m.jumps.count == 1, "long enough to read who it was")
        clock.withLock { $0 += 2 }
        m.updateAges(); #expect(m.jumps.isEmpty)
        p.set(50, zoom); await m.cameForward(60)?.value; clock.withLock { $0 += 61 }; await m.cameForward(50)?.value
        #expect(m.jumps.first { $0.blocker.displayName == "Zoom" }?.count == 2)
    }
    @Test func typingIsMentioned() async {
        let (m, _) = model(input(key: 0.2, keysAfter: 5))
        await m.cameForward(50)?.value
        #expect(m.jumps.first?.whileTyping == true); #expect(Labels.focusRowDetail(m.jumps[0]) == "Jumped to the front while you were typing, just now")
    }
    @Test func theNextAppAfterOneClosedIsNoThief() async {
        let (m, p) = model()
        await m.cameForward(60)?.value
        let task = m.cameForward(50); p.set(60, nil); await task?.value
        #expect(m.jumps.map(\.blocker.displayName) == ["Pages"])
    }
    @Test func steppingBackIsNotAnotherJumpButComingAgainIs() async {
        let (m, _) = model()
        await m.cameForward(60)?.value; await m.cameForward(50)?.value; await m.cameForward(60)?.value
        #expect(m.jumps.map(\.count) == [1, 1])
        await m.cameForward(50)?.value
        #expect(m.jumps.first?.blocker.displayName == "Zoom"); #expect(m.jumps.first?.count == 2)
    }
    @Test func anAppThatClosedStaysOnTheListWithoutAQuitButton() async throws {
        let (m, p) = model()
        await m.cameForward(50)?.value; #expect(m.jumps[0].quitTarget != nil)
        p.set(50, nil); m.updateAges()
        let jump = try #require(m.jumps.first)
        #expect(jump.quitTarget == nil); #expect(Labels.focusExplain(jump).hasSuffix("It has closed since then."))
        m.open(jump); m.quit(); #expect(m.state.waitStage == nil)
    }
    @Test func theLockScreenAndWholditItselfAreLeftOut() async {
        let (m, _) = model()
        for pid in [80, 60, 999, 1234] as [pid_t] { await m.cameForward(pid)?.value }
        #expect(m.jumps.isEmpty)
    }
    @Test func partsOfMacOSAreNamedInPlainWordsAndNotOfferedForQuitting() async {
        let (m, _) = model()
        await m.cameForward(70)?.value
        #expect(m.jumps.first?.blocker.displayName == "A macOS message"); #expect(m.jumps.first?.blocker.quitTarget == nil)
    }
    @Test func aMacThatSleptInBetweenProvesNothing() async {
        let clock = OSAllocatedUnfairLock(initialState: Self.now), (m, _) = model(clock: clock)
        let task = m.cameForward(50); clock.withLock { $0 += 600 }; await task?.value
        #expect(m.jumps.isEmpty)
    }

    // MARK: Fixing

    func settle(_ m: FocusModel, until done: (FocusState) -> Bool) async throws {
        for _ in 0..<600 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(5)) }
        Issue.record("stuck in \(m.state)")
    }
    @Test func quittingItTakesItOffTheList() async throws {
        let q = FakeQuitter(), (m, _) = model(nil, q)
        await m.cameForward(50)?.value; m.open(try #require(m.jumps.first))
        m.quit(); try await settle(m) { $0.isClosed }
        #expect(q.log == ["ask 50"]); #expect(m.jumps.isEmpty); #expect(m.state.mood == .popped)
    }
    @Test func forceComesLastAndOnlyWhenConfirmed() async throws {
        let q = FakeQuitter(exitsAfterWaits: 1000), (m, _) = model(nil, q)
        await m.cameForward(50)?.value; m.open(try #require(m.jumps.first))
        m.forceQuit(userConfirmed: true); #expect(q.log.isEmpty)
        m.quit(); try await settle(m) { $0.waitStage == .canForce }
        m.forceQuit(userConfirmed: false); #expect(q.log == ["ask 50"])
        m.stopWaiting(); #expect(m.state.waitStage == nil); #expect(!m.state.isIdle); #expect(m.jumps.count == 1)
    }
    @Test func aRefusalIsNotSuccess() async throws {
        let (m, _) = model(nil, FakeQuitter(error: .changed))
        await m.cameForward(50)?.value; m.open(try #require(m.jumps.first))
        m.quit(); try await settle(m) { $0.mood == .sorry }; #expect(m.jumps.count == 1)
    }

    /// The real clock of this Mac. Only that it answers.
    @Test func macOSTellsWhenWithoutAPermission() {
        let i = SystemInput().now()
        // Not that "any" is the latest: on a Mac without a keyboard and mouse, macOS counts special events only as those.
        for ago in [i.click, i.key, i.modifier, i.any] { #expect(ago >= 0); #expect(ago.isFinite) }
    }
}
