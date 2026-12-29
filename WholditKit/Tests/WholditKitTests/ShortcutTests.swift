import Foundation
import os
import Testing
@testable import WholditKit

/// Secure Input as a script: one entry for each look, one second apart. The last one stays.
final class FakeSecureInput: SecureInputReading {
    struct Look { var isOn = true; var pid: pid_t?; var front: pid_t? }
    private let looks: OSAllocatedUnfairLock<(all: [Look], at: TimeInterval)>
    let registry: pid_t?
    init(_ looks: [Look], registry: pid_t? = nil) { self.looks = .init(initialState: (looks, 0)); self.registry = registry }
    /// Goes on with these from the next look.
    func then(_ new: [Look]) { looks.withLock { $0.all = new } }
    var now: TimeInterval { looks.withLock { $0.at } }
    func next() -> (isOn: Bool, session: pid_t?, front: pid_t?) { looks.withLock { l in l.at += 1; let x = l.all.count > 1 ? l.all.removeFirst() : l.all[0]; return (x.isOn, x.isOn ? x.pid : nil, x.front) } }
    func registryPID() async -> pid_t? { registry }
}

@Suite(.timeLimit(.minutes(1))) @MainActor struct ShortcutTests {
    typealias Sample = SecureInputSample
    typealias Look = FakeSecureInput.Look
    let vault = "/Applications/Vault.app", editor = "/Applications/Editor.app", terminal = "/System/Applications/Utilities/Terminal.app"
    nonisolated static let own: pid_t = 999

    // MARK: Reading

    @Test func readsWhoFromTheRealRegistry() throws {
        #expect(SecureInput.pid(inRegistry: try fixture("ioreg-secure-input-on.plist"), user: 501) == 673)
        #expect(SecureInput.pid(inRegistry: try fixture("ioreg-secure-input-off.plist"), user: 501) == nil)
        #expect(SecureInput.pid(inRegistry: try fixture("ioreg-secure-input-on.plist"), user: 502) == nil, "another user's session")
        #expect(SecureInput.pid(inRegistry: Data("nonsense".utf8), user: 501) == nil)
    }
    @Test func theRegistryIsOnlyAskedWhenTheSessionDoesNotSay() async {
        let silent = inspector(FakeSecureInput([Look(pid: nil, front: 60)], registry: 50)), clear = inspector(FakeSecureInput([Look(pid: 61, front: 60)], registry: 50)), off = inspector(FakeSecureInput([Look(isOn: false, front: 60)], registry: 50))
        #expect(await silent.look().holder?.pid == 50); #expect(await clear.look().holder?.pid == 61); #expect(await off.look().holder == nil)
    }
    /// Asks this Mac, and changes nothing.
    @Test func askingARealMacDoesNotFail() async { _ = await ShortcutInspector().look() }

    // MARK: The rule

    func holder(_ pid: pid_t, start: UInt64 = 1) -> SecureInputSample.Holder { .init(pid: pid, startSeconds: start, startMicroseconds: 0) }
    func verdicts(_ samples: [Sample]) -> [SecureInputRule.Verdict] { var rule = SecureInputRule(); return samples.map { rule.add($0) } }
    /// One look a second, from second 0.
    func seconds(_ range: ClosedRange<Int>, _ h: SecureInputSample.Holder?, _ front: SecureInputSample.Front) -> [Sample] { range.map { Sample(time: TimeInterval($0), isOn: true, holder: h, front: front) } }

    @Test func stuckOnlyAfterTenSecondsBehindAnotherApp() {
        let v = verdicts(seconds(0...10, holder(50), .other))
        #expect(v[9] == .watching); #expect(v[10] == .stuck(holder(50)))
    }
    @Test func theAppInFrontIsNeverStuck() {
        #expect(verdicts(seconds(0...60, holder(50), .holder)).allSatisfy { $0 == .inFront(holder(50)) })
    }
    @Test func theTenSecondsStartAgain() {
        let off = Sample(time: 6, isOn: false, holder: nil, front: .other)
        #expect(verdicts(seconds(0...5, holder(50), .other) + [off] + seconds(7...16, holder(50), .other)).last == .watching, "it was off in between")
        #expect(verdicts(seconds(0...5, holder(50), .other) + seconds(6...15, holder(51), .other)).last == .watching, "somebody else")
        #expect(verdicts(seconds(0...5, holder(50), .other) + seconds(6...15, holder(50, start: 2), .other)).last == .watching, "the same number, another process")
        #expect(verdicts(seconds(0...5, holder(50), .other) + seconds(6...7, holder(50), .holder) + seconds(8...17, holder(50), .other)).last == .watching, "it was in front in between")
        #expect(verdicts(seconds(0...2, holder(50), .other) + seconds(60...62, holder(50), .other)).last == .watching, "nobody looked in between, for example because the Mac slept")
    }
    @Test func withoutKnowingWhoIsInFrontNobodyIsBlamed() {
        #expect(verdicts(seconds(0...60, holder(50), .unknown)).allSatisfy { $0 == .watching })
    }
    /// Measured on macOS 27.2: the name is always that of the app in front, whoever holds it. This is what those looks give.
    @Test func macOS27NamesWhoeverIsInFrontAndNobodyIsBlamedForIt() {
        let v = verdicts(seconds(0...20, holder(50), .holder) + seconds(21...40, holder(60), .holder))
        #expect(!v.contains { if case .stuck = $0 { true } else { false } })
    }
    /// A password field lets go as soon as another app comes to the front. So when Wholdit is in front and it's still on, it's stuck.
    @Test func stillOnWhileWholditIsInFrontIsStuckWithoutAName() {
        let v = verdicts(seconds(0...10, nil, .wholdit)); #expect(v[9] == .watching); #expect(v[10] == .stuck(nil))
        #expect(verdicts(seconds(0...60, nil, .other)).allSatisfy { $0 == .watching }, "someone may be typing a password there")
    }
    @Test func whatWasProvenStaysUntilItIsOff() {
        let proven = seconds(0...10, nil, .wholdit)
        #expect(verdicts(proven + seconds(11...15, holder(60), .holder)).last == .stuck(nil), "another app in front changes nothing about it")
        #expect(verdicts(proven + [Sample(time: 11, isOn: false, holder: nil, front: .holder)] + seconds(12...13, holder(60), .holder)).last == .inFront(holder(60)))
        #expect(verdicts(seconds(0...10, holder(50), .other) + seconds(11...12, holder(50), .holder)).last == .stuck(holder(50)), "shown by the user, and still on")
        #expect(verdicts(seconds(0...10, holder(50), .other) + seconds(11...12, holder(60), .holder)).last == .inFront(holder(60)), "it has let go")
        #expect(verdicts(proven + seconds(11...21, holder(50), .other)).last == .stuck(holder(50)), "a name is better than none")
    }

    // MARK: Who

    func inspector(_ input: FakeSecureInput) -> ShortcutInspector {
        let p = [snap("\(vault)/Contents/MacOS/Vault", pid: 50), snap("\(vault)/Contents/Helpers/Helper", pid: 51, parent: 50), snap("\(editor)/Contents/MacOS/Editor", pid: 60), snap("\(terminal)/Contents/MacOS/Terminal", pid: 70), snap(ShortcutInspector.loginWindow, pid: 80, uid: 0),
                 snap("/System/Library/Frameworks/Security.framework/Versions/A/MachServices/SecurityAgent.bundle/Contents/MacOS/SecurityAgent", pid: 81, uid: 92), snap("/opt/keys/typer", pid: 90)]
        let apps = FakeApps([50: AppInfo(name: "Vault", bundlePath: vault, isRegular: true), 60: AppInfo(name: "Editor", bundlePath: editor, isRegular: true), 70: AppInfo(name: "Terminal", bundlePath: terminal, isRegular: true)])
        return ShortcutInspector(input: input, resolver: ProcessResolver(processes: FakeProcesses(p), apps: apps, guard: ProcessGuard(userID: 501, ownPID: Self.own)), ownPID: Self.own, now: { input.now })
    }
    func who(_ pid: pid_t) async -> SecureHolder { let i = inspector(FakeSecureInput([Look(pid: pid, front: 60)])); return i.name(await i.look().holder) }

    @Test func namesTheHolder() async {
        guard case .app(let b) = await who(51) else { Issue.record("no app"); return }
        #expect(b.displayName == "Vault"); #expect(b.quitTarget?.pid == 50, "a helper belongs to its app")
        guard case .lockScreen = await who(80) else { Issue.record("loginwindow is not an app"); return }
        guard case .gone = await who(4000) else { Issue.record("no process, so no name"); return }
        guard case .app(let system) = await who(81) else { Issue.record("no system"); return }
        #expect(system.quitTarget == nil); #expect(system.kind == .system)
        #expect(await inspector(FakeSecureInput([Look(pid: Self.own, front: Self.own)])).look().holder == nil, "Wholdit has no password field, so that name is wrong")
    }
    @Test func aHelperOfTheAppInFrontIsTheAppInFront() async {
        #expect(await inspector(FakeSecureInput([Look(pid: 51, front: 50)])).look().front == .holder)
        #expect(await inspector(FakeSecureInput([Look(pid: 51, front: 60)])).look().front == .other)
        #expect(await inspector(FakeSecureInput([Look(pid: 51, front: Self.own)])).look().front == .wholdit)
        #expect(await inspector(FakeSecureInput([Look(pid: 51, front: nil)])).look().front == .unknown)
    }

    // MARK: The card

    func model(_ input: FakeSecureInput, _ q: FakeQuitter = FakeQuitter()) -> ShortcutModel {
        let m = ShortcutModel(inspector: inspector(input), quitter: q, recheck: .milliseconds(2), pause: .milliseconds(2), quickPause: .milliseconds(1)); m.isShown = true; return m
    }
    func settle(_ m: ShortcutModel, until done: (ShortcutState) -> Bool) async throws {
        for _ in 0..<800 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(3)) }
        Issue.record("stuck in \(m.state)")
    }
    func isStuck(_ s: ShortcutState) -> Bool { if case .shown(.stuck, _) = s { true } else { false } }
    func text(_ m: ShortcutModel) -> String { "\(Labels.shortcutHeadline(m.state)) \(Labels.shortcutLine(m.state) ?? "")" }

    @Test func offIsAnsweredAtOnce() async throws {
        let m = model(FakeSecureInput([Look(isOn: false, front: 60)])); m.check(); try await settle(m) { !$0.isLooking }
        #expect(text(m).hasPrefix("Nothing is blocking your shortcuts")); #expect(text(m).contains("two apps")); #expect(m.state.mood == .idle, "nothing was fixed, so no pop")
    }
    /// It went off when Wholdit came to the front. So it was the app that was in front, whatever macOS says about names.
    @Test func theAppThatWasInFrontIsNormal() async throws {
        let m = model(FakeSecureInput([Look(pid: 60, front: 60), Look(isOn: false, front: Self.own)])); var order: [String] = []
        m.check(comeToFront: { order.append("front") }, goBack: { order.append("back") }); try await settle(m) { !$0.isLooking }
        guard case .shown(.inFront(let b, stillOn: false), _) = m.state else { Issue.record("\(m.state)"); return }
        #expect(b?.displayName == "Editor"); #expect(text(m).contains("normal while you type a password")); #expect(order == ["front", "back"], "the user gets their app back")
    }
    /// Seen with the real app: a program in the background let go after six seconds, and the browser in front got the blame.
    @Test func whatGoesOffLaterWasNotTheAppInFront() async throws {
        let own = Look(pid: Self.own, front: Self.own)
        let m = model(FakeSecureInput([Look(pid: 60, front: 60), own, own, own, Look(isOn: false, front: Self.own)])); m.check(); try await settle(m) { !$0.isLooking }
        #expect(m.state.isReleased); #expect(!text(m).contains("Editor"))
    }
    @Test func terminalHasItsOwnSwitch() async throws {
        let m = model(FakeSecureInput([Look(pid: 70, front: 70), Look(isOn: false, front: Self.own)])); m.check(); try await settle(m) { !$0.isLooking }
        #expect(text(m).contains("Secure Keyboard Entry"))
        let stuck = model(FakeSecureInput([Look(pid: 70, front: 60)])); stuck.check(); try await settle(stuck, until: isStuck)
        #expect(text(stuck).contains("Secure Keyboard Entry")); #expect(stuck.quitTarget == nil, "quitting it would close all its windows")
    }
    @Test func stuckWithAName() async throws {
        let m = model(FakeSecureInput([Look(pid: 50, front: 60)])); m.check(); try await settle(m, until: isStuck)
        #expect(text(m) == "Vault is blocking your shortcuts It still thinks you're typing a password."); #expect(m.state.mood == .found); #expect(m.stuck != nil)
    }
    @Test func stuckWithoutANameNeverNamesAnyone() async throws {
        let input = FakeSecureInput([Look(pid: 60, front: 60), Look(pid: Self.own, front: Self.own)]), m = model(input); m.check(); try await settle(m, until: isStuck)
        #expect(text(m).hasPrefix("Something is blocking your shortcuts")); #expect(!text(m).contains("Editor")); #expect(m.quitTarget == nil); #expect(m.state.mood == .sorry)
        input.then([Look(pid: 60, front: 60)]); try await Task.sleep(for: .milliseconds(40)); #expect(isStuck(m.state)); #expect(!text(m).contains("Editor"))
        input.then([Look(isOn: false, front: 60)]); try await settle(m) { $0.isReleased } // the user has found it
        #expect(m.state.mood == .popped); #expect(m.stuck == nil)
    }
    @Test func theLockScreenAndAnAppThatIsGoneAreExplained() async throws {
        for pid in [80, 4000] as [pid_t] {
            let m = model(FakeSecureInput([Look(pid: pid, front: 60)])); m.check(); try await settle(m, until: isStuck)
            #expect(text(m).hasPrefix("Your shortcuts are blocked")); #expect(text(m).contains("unlock")); #expect(m.quitTarget == nil); #expect(m.state.mood == .sorry)
        }
    }
    /// The user went on typing somewhere else before the ten seconds were over.
    @Test func whenItCannotBeToldNobodyIsBlamed() async throws {
        let m = model(FakeSecureInput([Look(pid: 60, front: 60)])); m.check(); try await settle(m) { !$0.isLooking }
        guard case .shown(.inFront(_, stillOn: true), _) = m.state else { Issue.record("\(m.state)"); return }
        #expect(!text(m).contains("Editor is")); #expect(text(m).contains("Check Again"))
    }
    @Test func theStartScreenOnlyKnowsWhatIsReallyStuck() async throws {
        let normal = model(FakeSecureInput([Look(pid: 60, front: 60)])), stuck = model(FakeSecureInput([Look(pid: 50, front: 60)]))
        for _ in 0..<400 where stuck.stuck == nil { try await Task.sleep(for: .milliseconds(3)) }
        #expect(stuck.stuck != nil); #expect(stuck.state.isIdle, "no card by itself"); #expect(normal.stuck == nil)
        stuck.open(); #expect(isStuck(stuck.state))
    }
    @Test func nothingIsReadWhileTheWindowIsClosed() async throws {
        let input = FakeSecureInput([Look(pid: 50, front: 60)]), m = model(input); m.isShown = false
        try await Task.sleep(for: .milliseconds(20)); let before = input.now; try await Task.sleep(for: .milliseconds(40))
        #expect(input.now == before); #expect(m.stuck == nil)
    }

    // MARK: Fixing

    @Test func quitThenCheckedThenFree() async throws {
        let input = FakeSecureInput([Look(pid: 50, front: 60)]), q = FakeQuitter(), m = model(input, q); m.check(); try await settle(m, until: isStuck)
        input.then([Look(isOn: false, front: 60)]); m.quit(); try await settle(m) { $0.isReleased }
        #expect(q.log == ["ask 50"]); #expect(text(m) == "Vault has closed Nothing is blocking your shortcuts any more."); #expect(m.state.mood == .popped)
    }
    /// macOS named the wrong app, or a second one had it, too.
    @Test func stillOnAfterwardsIsNoSuccessAndTheNextOneIsNamed() async throws {
        let input = FakeSecureInput([Look(pid: 50, front: 60)]), m = model(input); m.check(); try await settle(m, until: isStuck)
        input.then([Look(pid: 90, front: 60)]); m.quit(); try await settle(m) { $0.note != nil }
        #expect(!m.state.isReleased); #expect(m.state.mood != .popped); #expect(text(m).hasPrefix("typer is blocking your shortcuts")); #expect(m.state.note?.hasPrefix("Vault has closed") == true)
    }
    @Test func leavingThePasswordFieldIsEnough() async throws {
        let input = FakeSecureInput([Look(pid: 50, front: 60)]), q = FakeQuitter(), m = model(input, q); m.check(); try await settle(m, until: isStuck)
        m.show(); input.then([Look(pid: 50, front: 50), Look(isOn: false, front: 50)]); try await settle(m) { $0.isReleased }
        for _ in 0..<50 where q.log.isEmpty { try await Task.sleep(for: .milliseconds(3)) }
        #expect(q.log == ["show 50"]); #expect(text(m).hasPrefix("Nothing is blocking your shortcuts any more"))
    }
    @Test func forceComesLastAndOnlyWhenConfirmed() async throws {
        let q = FakeQuitter(exitsAfterWaits: 1000), m = model(FakeSecureInput([Look(pid: 50, front: 60)]), q); m.check(); try await settle(m, until: isStuck)
        m.forceQuit(userConfirmed: true); #expect(q.log.isEmpty)
        m.quit(); try await settle(m) { $0.waitStage == .canForce }
        m.forceQuit(userConfirmed: false); #expect(q.log == ["ask 50"]); m.stopWaiting(); #expect(m.state.waitStage == nil); #expect(!m.state.isIdle)
    }
}
