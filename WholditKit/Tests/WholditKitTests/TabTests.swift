import Foundation
import os
import Testing
@testable import WholditKit

/// A browser with tabs that do as they are told, unless the test says otherwise.
final class FakeTabs: TabControlling {
    struct State { var tabs: [PlayingTab], quiet: Set<UUID> = [], isAllowed = true, log: [String] = [], opened = 0 }
    let state: OSAllocatedUnfairLock<State>
    let pauses: Bool, mutes: Bool, closes: Bool
    /// Another player that the play key may start.
    let onKey: (@Sendable () -> Void)?
    init(_ titles: [String], isAllowed: Bool = true, pauses: Bool = true, mutes: Bool = true, closes: Bool = true, onKey: (@Sendable () -> Void)? = nil) {
        state = .init(initialState: State(tabs: titles.map { PlayingTab(id: UUID(), title: $0) }, isAllowed: isAllowed))
        self.pauses = pauses; self.mutes = mutes; self.closes = closes; self.onKey = onKey
    }
    var log: [String] { state.withLock { $0.log } }
    var isAllowed: Bool { state.withLock { $0.isAllowed } }
    func askForPermission() { state.withLock { $0.log.append("ask") } }
    func noticeWindows() async { state.withLock { $0.log.append("windows") } }
    func openPermissionSettings() { state.withLock { $0.log.append("settings") } }
    func playing(in browser: ProcessIdentity) async -> [PlayingTab] { state.withLock { s in s.opened += 1; return s.tabs.filter { !s.quiet.contains($0.id) } } }
    /// A paused tab that the play key wakes up instead.
    let sleeper = OSAllocatedUnfairLock<Bool?>(initialState: nil)
    func hasCompany(_ tab: PlayingTab) async -> Bool { sleeper.withLock { $0 == true } }
    func isQuiet(_ tab: PlayingTab) async -> Bool { state.withLock { $0.quiet.contains(tab.id) } }
    private func end(_ tab: PlayingTab, _ word: String, _ works: Bool) -> Bool { state.withLock { $0.log.append("\(word) \(tab.title)"); if works { $0.quiet.insert(tab.id) }; return works } }
    func mute(_ tab: PlayingTab) async -> Bool { end(tab, "mute", mutes) }
    func close(_ tab: PlayingTab) async -> Bool { end(tab, "close", closes) }
    func show(_ tab: PlayingTab) async { state.withLock { $0.log.append("show \(tab.title)") } }
    func pressPlayPause() async { state.withLock { s in s.log.append("key"); if pauses { s.quiet.formUnion(s.tabs.map(\.id)) } }; sleeper.withLock { if let on = $0 { $0 = !on } }; onKey?() }
}
/// Players can come and go.
final class LiveHearing: SoundHearing {
    let sounds = OSAllocatedUnfairLock<[HeardSound]>(initialState: [])
    let listeningSince: Date? = Date(timeIntervalSince1970: 0)
    func start(_ onNews: @escaping @Sendable () -> Void) {}
    func heard() -> [HeardSound] { sounds.withLock { $0 } }
}

@Suite(.timeLimit(.minutes(1))) @MainActor struct TabTests {
    // MARK: Names of tabs, as Brave and Chrome 159 give them

    @Test func readsTheTitleAndTheSound() {
        func read(_ label: String, _ buttons: [String] = ["Mute tab", "Close"]) -> String { let r = TabLabel.read(label, buttons: buttons); return "\(r.title)|\(r.sound)\(r.isPinned ? "|pinned" : "")" }
        #expect(read("Loud page – Audio playing - Memory usage - 16.3 MB") == "Loud page|playing")
        #expect(read("Loud page – Audio muted - Memory usage - 16.3 MB") == "Loud page|muted")
        #expect(read("Video A - Audio playing") == "Video A|playing")
        #expect(read("Game – Pinned – Audio playing - Memory usage - 15.8 MB", ["Mute tab"]) == "Game|playing|pinned")
        #expect(read("Video A – Audiowiedergabe – Arbeitsspeichernutzung – 17,2\u{a0}MB", ["Stummschalten", "Schließen"]) == "Video A|playing")
        #expect(read("Video A - ऑडियो चलाया जा रहा है - मेमोरी का इस्तेमाल - 17.3 एमबी", ["टैब म्यूट करें", "बंद करें"]) == "Video A|playing")
        #expect(read("Video A - ऑडियो म्यूट किया गया", ["टैब म्यूट करें"]) == "Video A|muted")
        #expect(read("Quiet page - Memory usage - 15.8 MB", ["Close"]) == "Quiet page - Memory usage - 15.8 MB|none")
        #expect(read("Call - Camera and microphone recording") == "Call - Camera and microphone recording|none")
        // With many tabs, the one in front has only its close button.
        #expect(read("Game – Audio playing - Memory usage - 15.8 MB", ["Close"]) == "Game|playing"); #expect(read("Game – Audio playing", ["Close"]) == "Game|playing")
    }
    @Test func wordsInATitleAreNotAnAnswer() {
        func sound(_ label: String, _ buttons: [String] = ["Mute tab", "Close"]) -> TabLabel.Sound { TabLabel.read(label, buttons: buttons).sound }
        #expect(sound("Edge - Audio playing - Some Community", ["Close"]) == .none, "part of a title")
        #expect(sound("Trick - Audio muted – Audio playing") == .playing, "the last words count"); #expect(sound("Trick - Audio playing – Audio muted") == .muted)
        #expect(sound("How to - Audio playing on a Mac") == .none, "only the start of other words")
    }
    /// All languages that the browsers come in: a title goes in, and the same title has to come out.
    @Test func everyLanguageIsRead() {
        #expect(TabPhrases.playing.count > 60); #expect(TabPhrases.muteButton.count > 50)
        for (formats, sound) in [(TabPhrases.playing, TabLabel.Sound.playing), (TabPhrases.muted, .muted)] { for f in formats {
            let r = TabLabel.read(f.replacingOccurrences(of: "$1", with: "Cats – and dogs"), buttons: ["Mute tab", "b"])
            #expect(r.title == "Cats – and dogs" && r.sound == sound, "\(f) \(r)")
        } }
    }
    @Test func aCounterInTheTitleIsNotAnotherPage() {
        #expect(TabLabel.isSame("(3) Inbox", "(12) Inbox")); #expect(TabLabel.isSame("Inbox", "(9+) Inbox")); #expect(!TabLabel.isSame("(3) Inbox", "(3) Other"))
    }
    @Test func onlyKnownBrowsersCount() {
        #expect(!BrowserTabs.supports(bundlePath: nil)); #expect(!BrowserTabs.supports(bundlePath: "/System/Applications/Music.app")); #expect(!BrowserTabs.supports(bundlePath: "/nowhere"))
    }

    /// In full screen macOS lists every tab four times. Two tabs that only have the same name are still two.
    @Test func aTabThatIsListedFourTimesIsOneTab() {
        let found = [("Quiet", 1), ("Loud", 2), ("Quiet", 1), ("Loud", 2), ("Loud", 3), ("Quiet", 1), ("Loud", 2)]
        #expect(BrowserTabs.once(found) { $0.1 == $1.1 }.map(\.1) == [1, 2, 3])
    }

    // MARK: Stopping

    let web = "/Applications/Web.app", now = Date(timeIntervalSince1970: 1_800_000_000)
    struct Setup { let m: SoundModel, tabs: FakeTabs, quitter: FakeQuitter, hearing: LiveHearing }
    /// The web browser is process 50 with a helper, 51, that plays for it. 60 is another player.
    func setup(_ tabs: FakeTabs, playing: [pid_t] = [51], quitter: FakeQuitter = FakeQuitter()) -> Setup {
        let hearing = LiveHearing(); play(playing, hearing)
        let inspector = SoundInspector(hearing: hearing, log: FakeSoundLog(reply: []), resolver: Self.resolver, findApp: { _ in nil }, ownPID: 999, isBrowser: { [web] in $0 == web }, now: { [now] in now })
        return Setup(m: SoundModel(inspector: inspector, browser: tabs, quitter: quitter, pause: .zero, tick: .milliseconds(1)), tabs: tabs, quitter: quitter, hearing: hearing)
    }
    nonisolated static let resolver = ProcessResolver(processes: FakeProcesses([snap("/Applications/Web.app/Contents/MacOS/Web", pid: 50), snap("/Applications/Web.app/Contents/Frameworks/Helper", pid: 51, parent: 50), snap("/Applications/Player.app/Contents/MacOS/Player", pid: 60)]),
        apps: FakeApps([50: AppInfo(name: "Web", bundlePath: "/Applications/Web.app", isRegular: true), 60: AppInfo(name: "Player", bundlePath: "/Applications/Player.app", isRegular: true)]), guard: ProcessGuard(userID: 501, ownPID: 999))
    func play(_ pids: [pid_t], _ h: LiveHearing) { Self.play(pids, h) }
    nonisolated static func play(_ pids: [pid_t], _ h: LiveHearing) { let new = pids.map { HeardSound(process: resolver.resolve($0), start: Date(timeIntervalSince1970: 1_799_999_990), end: nil) }; h.sounds.withLock { $0 = new } }
    func wait(_ m: SoundModel, _ done: () -> Bool) async throws { for _ in 0..<800 { if done() { return }; try await Task.sleep(for: .milliseconds(5)) }; Issue.record("stuck in \(m.state)") }
    func list(_ m: SoundModel) -> [String]? { if case .tabs(let maker, _) = m.state { maker.tabs.map(\.title) } else { nil } }
    func note(_ m: SoundModel) -> String? { if case .tabs(_, let n) = m.state { n } else { nil } }
    func stopped(_ m: SoundModel) -> String? { if case .stopped(let s) = m.state { Labels.stopped(s) } else { nil } }
    /// Until the card with the tabs is there.
    func open(_ s: Setup) async throws -> [PlayingTab] {
        s.m.refresh(); try await wait(s.m) { s.m.report != nil }
        s.m.open(try #require(s.m.report?.makers.first { $0.browser?.pid == 50 })); try await wait(s.m) { list(s.m) != nil }
        guard case .tabs(let maker, _) = s.m.state else { return [] }
        return maker.tabs
    }

    @Test func theListNamesTheTab() async throws {
        let s = setup(FakeTabs(["Video A"])); s.m.refresh(); try await wait(s.m) { s.m.report != nil }
        #expect(s.m.report.map { Labels.soundDetail($0.makers[0]) } == "“Video A” is playing"); #expect(s.m.report?.makers[0].browser?.pid == 50)
        let blind = setup(FakeTabs(["Video A"], isAllowed: false)); blind.m.refresh(); try await wait(blind.m) { blind.m.report != nil }
        #expect(blind.m.report.map { Labels.soundDetail($0.makers[0]) } == "Using the speakers now"); #expect(blind.tabs.state.withLock { $0.opened } == 0, "looks at nothing without permission"); #expect(blind.tabs.log.isEmpty, "and doesn't ask by itself")
    }
    @Test func permissionIsAskedOnTheCardAndNoticed() async throws {
        let s = setup(FakeTabs(["Video A"], isAllowed: false)); s.m.refresh(); try await wait(s.m) { s.m.report != nil }
        s.m.open(try #require(s.m.report?.makers.first)); guard case .needsPermission = s.m.state else { Issue.record("\(s.m.state)"); return }
        #expect(s.tabs.log.isEmpty); s.m.givePermission(); #expect(s.tabs.log == ["ask"])
        s.tabs.state.withLock { $0.isAllowed = true }
        try await wait(s.m) { list(s.m) == ["Video A"] }
    }
    /// The card can stay open for hours. A browser that has quit since plays nothing, so nothing may be called "still playing".
    @Test func aBrowserThatHasQuitIsNotStillPlaying() async throws {
        let s = setup(FakeTabs(["A"], mutes: false)); let t = try await open(s)
        s.tabs.state.withLock { $0.tabs = [] }; play([], s.hearing)
        s.m.stop(t[0], by: .mute); try await wait(s.m) { s.m.state.isIdle }
    }
    /// macOS only lists the windows of the desktop in front, so they are noticed as the user comes by.
    @Test func windowsAreNoticedWhenTheDesktopChangesButOnlyWithPermission() async throws {
        let s = setup(FakeTabs(["Video A"])); s.m.desktopChanged(); s.m.desktopChanged()
        for _ in 0..<200 where s.tabs.log.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        try await Task.sleep(for: .milliseconds(30)); #expect(s.tabs.log == ["windows"], "once for several changes in a row")
        let blind = setup(FakeTabs(["Video A"], isAllowed: false)); blind.m.desktopChanged()
        try await Task.sleep(for: .milliseconds(60)); #expect(blind.tabs.log.isEmpty)
    }
    /// A switch that is on for an older version does nothing. Once that one is off the list, only asking puts Wholdit back on it.
    @Test func askingAgainPutsItBackOnTheListAndExplainsTheOldSwitch() async throws {
        let s = setup(FakeTabs(["Video A"], isAllowed: false)); s.m.refresh(); try await wait(s.m) { s.m.report != nil }
        s.m.open(try #require(s.m.report?.makers.first)); #expect(!s.m.hasAsked); #expect(!Labels.permissionHint(hasAsked: false).contains("older version"))
        s.m.givePermission(); #expect(s.m.hasAsked); #expect(Labels.permissionHint(hasAsked: true).contains("older version"))
        s.m.givePermission(); #expect(s.tabs.log == ["ask", "ask", "settings"])
    }
    @Test func pausesTheOnlyTab() async throws {
        let s = setup(FakeTabs(["Video A"])); let t = try await open(s)
        s.m.stop(t[0], by: .pause); try await wait(s.m) { stopped(s.m) == "Paused" }
        #expect(s.tabs.log == ["key"]); #expect(s.quitter.log.isEmpty)
    }
    @Test func whatCannotBePausedIsMutedAndSaidSo() async throws {
        let s = setup(FakeTabs(["Game"], pauses: false)); let t = try await open(s)
        s.m.stop(t[0], by: .pause); try await wait(s.m) { stopped(s.m) == "Muted" }
        #expect(s.tabs.log == ["key", "mute Game"])
        if case .stopped(let r) = s.m.state { #expect(Labels.stoppedText(r)?.contains("can't be paused") == true) }
    }
    /// The play key goes to one player, chosen by macOS. If it started another one, that has to be undone.
    @Test func aPlayerThatWasStartedByMistakeIsStoppedAgain() async throws {
        let hearing = OSAllocatedUnfairLock<LiveHearing?>(initialState: nil), presses = OSAllocatedUnfairLock(initialState: 0)
        let s = setup(FakeTabs(["Game"], pauses: false, onKey: { let n = presses.withLock { $0 += 1; return $0 }; if let h = hearing.withLock({ $0 }) { Self.play(n % 2 == 1 ? [51, 60] : [51], h) } }))
        hearing.withLock { $0 = s.hearing }
        let t = try await open(s); s.m.stop(t[0], by: .pause); try await wait(s.m) { stopped(s.m) == "Muted" }
        #expect(s.tabs.log == ["key", "key", "mute Game"]); #expect(s.hearing.heard().count == 1)
    }
    @Test func anotherTabThatWokeUpIsStoppedAgain() async throws {
        let s = setup(FakeTabs(["Game"], pauses: false)); s.tabs.sleeper.withLock { $0 = false }
        let t = try await open(s); s.m.stop(t[0], by: .pause); try await wait(s.m) { stopped(s.m) == "Muted" }
        #expect(s.tabs.log == ["key", "key", "mute Game"]); #expect(s.tabs.sleeper.withLock { $0 } == false)
    }
    /// With many tabs the browser switches its own button off.
    @Test func whatCannotBePausedOrMutedIsSaid() async throws {
        let s = setup(FakeTabs(["Game"], pauses: false)); s.tabs.state.withLock { $0.tabs[0].canMute = false }
        let t = try await open(s); s.m.stop(t[0], by: .pause); try await wait(s.m) { note(s.m) != nil }
        #expect(s.tabs.log == ["key"]); #expect(note(s.m)?.contains("can't be paused") == true)
    }
    @Test func pauseIsOnlyForTheOnlySound() async throws {
        let two = setup(FakeTabs(["A", "B"])); let t = try await open(two)
        if case .tabs(let maker, _) = two.m.state { #expect(!two.m.canPause(maker)) }
        two.m.stop(t[0], by: .pause); try await wait(two.m) { list(two.m) == ["A", "B"] }; #expect(two.tabs.log.isEmpty)
        let other = setup(FakeTabs(["A"])); let a = try await open(other)
        if case .tabs(let maker, _) = other.m.state { #expect(other.m.canPause(maker)); play([51, 60], other.hearing); #expect(!other.m.canPause(maker)) }
        other.m.stop(a[0], by: .pause); try await wait(other.m) { list(other.m) == ["A"] }; #expect(other.tabs.log.isEmpty, "the player started after the button was drawn")
    }
    @Test func closingOneOfTwoLeavesTheOther() async throws {
        let s = setup(FakeTabs(["A", "B"])); let t = try await open(s)
        s.m.stop(t[1], by: .close); try await wait(s.m) { list(s.m) == ["A"] }
        s.m.stop(t[1], by: .close); #expect(s.tabs.log == ["close B"], "it isn't on the card any more")
        s.m.stop(t[0], by: .close); try await wait(s.m) { stopped(s.m) == "Tab closed" }; #expect(s.tabs.log == ["close B", "close A"])
    }
    @Test func nothingIsClaimedThatDidNotHappen() async throws {
        for (action, words) in [(TabAction.close, "still open"), (.mute, "didn't work"), (.pause, "can't be paused")] {
            let s = setup(FakeTabs(["A"], pauses: false, mutes: false, closes: false)); let t = try await open(s)
            s.m.stop(t[0], by: action); try await wait(s.m) { note(s.m) != nil }
            #expect(note(s.m)?.contains(words) == true); #expect(s.m.state.mood == .sorry)
        }
    }
    @Test func aTabThatCannotBeFoundIsNotInvented() async throws {
        let s = setup(FakeTabs([])); _ = try await open(s)
        #expect(list(s.m) == []); #expect(Labels.announcement(s.m.state)?.contains("can't see which tab") == true)
    }
    @Test func quittingAsksFirstAndForcesOnlyWhenTold() async throws {
        let s = setup(FakeTabs(["A"]), quitter: FakeQuitter(exitsAfterWaits: 900)); _ = try await open(s)
        s.m.forceQuit(userConfirmed: true); #expect(s.quitter.log.isEmpty, "never first")
        s.m.quit(); try await wait(s.m) { if case .waiting(_, .canForce) = s.m.state { true } else { false } }
        #expect(s.quitter.log == ["ask 50"], "the browser and not its helper")
        s.m.forceQuit(userConfirmed: false); #expect(s.quitter.log.count == 1)
        s.m.forceQuit(userConfirmed: true); try await wait(s.m) { stopped(s.m) == "Web has closed" }; #expect(s.quitter.log == ["ask 50", "force 50 true"])
        let refused = setup(FakeTabs(["A"]), quitter: FakeQuitter(error: .requestNotSent)); _ = try await open(refused)
        refused.m.quit(); try await wait(refused.m) { note(refused.m) == Sentences.couldNotAsk }
    }
    @Test func goingBackStopsTheWork() async throws {
        let s = setup(FakeTabs(["A"], pauses: false)); let t = try await open(s)
        s.m.stop(t[0], by: .pause); try await wait(s.m) { s.tabs.log == ["key"] }; s.m.reset(); try await Task.sleep(for: .milliseconds(80)); #expect(s.m.state.isIdle); #expect(!s.tabs.log.contains("mute A"))
    }
}
