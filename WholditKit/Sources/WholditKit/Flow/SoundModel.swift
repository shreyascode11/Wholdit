import class AppKit.NSWorkspace
import Foundation
import Observation

public enum TabAction: Sendable, Hashable { case pause, mute, close }

/// What was really achieved, after checking.
public enum SoundStopped: Sendable, Hashable {
    case paused(PlayingTab), muted(PlayingTab), closed(PlayingTab), quit(String)
    /// The page has no pause that macOS can reach.
    case mutedInstead(PlayingTab)
}

public enum SoundState: Sendable {
    case idle
    case needsPermission(SoundMaker)
    case looking(SoundMaker)
    /// The maker's `tabs` are the ones that play now.
    case tabs(SoundMaker, note: String?)
    case working(SoundMaker, TabAction)
    case waiting(Blocker, stage: WaitStage)
    case stopped(SoundStopped)

    public var isIdle: Bool { if case .idle = self { true } else { false } }
    public var mood: Mood {
        switch self {
        case .idle: .idle
        case .needsPermission: .found
        case .looking: .looking
        case .tabs(let m, let note): note != nil || m.tabs.isEmpty ? .sorry : .found
        case .working, .waiting: .working
        case .stopped: .popped
        }
    }
}

/// What "Who made that sound?" shows, and the only code that stops a sound.
@MainActor @Observable public final class SoundModel {
    public internal(set) var state: SoundState = .idle
    /// `nil` until the first look is done.
    public internal(set) var report: SoundReport?
    /// The user has pressed the button for the permission, and may need more help with it.
    public internal(set) var hasAsked = false
    /// The log and the tabs are only read while someone can see the answer.
    @ObservationIgnored public var isShown = false

    private let inspector: SoundInspector
    private let browser: any TabControlling
    private let quitter: any ProcessQuitting
    /// The log needs a moment to get the entry for a sound that has just started.
    private let pause: Duration
    /// How often to check whether something has happened yet.
    private let tick: Duration
    @ObservationIgnored private var logged: [LoggedSound]?
    @ObservationIgnored private var isLooking = false
    /// Something was heard while we were looking.
    @ObservationIgnored private var hasNews = false
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var watcher: FrontWatcher?
    @ObservationIgnored private var noticing: Task<Void, Never>?

    public convenience init() {
        self.init(inspector: SoundInspector(hearing: SoundWatcher(), log: SoundLog(), resolver: ProcessResolver(),
                                            findApp: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)?.path }, ownPID: getpid()),
                  browser: BrowserTabs(), quitter: ProcessActions(), pause: .milliseconds(400), tick: .milliseconds(150))
    }
    init(inspector: SoundInspector, browser: any TabControlling, quitter: any ProcessQuitting, pause: Duration, tick: Duration) {
        self.inspector = inspector; self.browser = browser; self.quitter = quitter; self.pause = pause; self.tick = tick
    }

    // MARK: The list

    public func start() {
        inspector.hearing.start { [weak self] in Task { @MainActor in self?.heardSomething() } }
        // Another desktop or another app in front can both mean a window that wasn't seen before.
        watcher = FrontWatcher { [weak self] _ in self?.desktopChanged() }
        desktopChanged()
    }
    func desktopChanged() {
        noticing?.cancel()
        noticing = Task { [browser, pause] in
            try? await Task.sleep(for: pause) // until the desktop has stopped moving
            if !Task.isCancelled, browser.isAllowed { await browser.noticeWindows() }
        }
    }
    private func heardSomething() { if isShown { look(after: pause) } }

    public func refresh() { look(after: .zero) }
    private func look(after pause: Duration) {
        // Never starts over, or steady news would keep the answer away.
        guard !isLooking else { hasNews = true; return }
        isLooking = true
        Task { [weak self, inspector] in
            try? await Task.sleep(for: pause)
            self?.hasNews = false
            let logged = await inspector.log.sounds()
            guard let self else { return }
            if let logged { self.logged = logged } // no answer this time says nothing about before
            await updateTabs()
            isLooking = false
            if hasNews, isShown { look(after: self.pause) }
        }
    }
    /// Without reading the log again.
    public func updateAges() { if report != nil { Task { await updateTabs() } } }
    private func updateTabs() async {
        let new = inspector.report(logged)
        var found: [ProcessIdentity: [PlayingTab]] = [:]
        // The card on screen holds on to its tabs, so they aren't looked up again under it.
        if browser.isAllowed, state.isIdle { for id in new.makers.compactMap(\.browser) { found[id] = await browser.playing(in: id) } }
        guard state.isIdle else { return }
        report = SoundReport(makers: new.makers.map { m in var m = m; m.tabs = m.browser.flatMap { found[$0] } ?? []; return m }, coversEverything: new.coversEverything, isReliable: new.isReliable)
    }

    public func show(_ maker: SoundMaker) { if let id = maker.showTarget { Task { [quitter] in _ = await quitter.show(id) } } }
    public func openNotificationSettings(_ maker: SoundMaker) { if let url = Self.settings(for: maker) { NSWorkspace.shared.open(url) } }

    nonisolated static func settings(for maker: SoundMaker) -> URL? {
        guard let app = maker.notificationApp else { return nil }
        var url = URLComponents(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
        url?.queryItems = [URLQueryItem(name: "id", value: app)]
        return url?.url
    }

    // MARK: A browser and its tabs

    public func open(_ maker: SoundMaker) {
        guard maker.browser != nil else { return }
        guard browser.isAllowed else {
            return run(.needsPermission(maker)) { model, turn in
                while model.isCurrent(turn) {
                    if model.browser.isAllowed { return model.findTabs(maker, note: nil) }
                    try? await Task.sleep(for: model.tick * 5)
                }
            }
        }
        findTabs(maker, note: nil)
    }
    public func givePermission() {
        // While Wholdit is on the list, macOS may not ask again, so the settings open too. When it was taken off, asking puts it back.
        browser.askForPermission()
        if hasAsked { browser.openPermissionSettings() }
        hasAsked = true
    }
    public func checkAgain() { if case .tabs(let maker, _) = state { findTabs(maker, note: nil) } }

    private func findTabs(_ maker: SoundMaker, note: String?) {
        run(.looking(maker)) { model, turn in
            let now = await model.withTabs(maker)
            if model.isCurrent(turn) { model.state = .tabs(now, note: note) }
        }
    }
    private func withTabs(_ maker: SoundMaker) async -> SoundMaker {
        var maker = maker
        if let id = maker.browser { maker.tabs = await browser.playing(in: id) }
        return maker
    }

    /// macOS gives play/pause to one player only. That is this tab when nothing else plays, in this browser or elsewhere.
    public func canPause(_ maker: SoundMaker) -> Bool {
        let others = inspector.playingNow().values.filter { $0.quitTarget != maker.browser }
        return maker.tabs.count == 1 && others.isEmpty
    }

    public func stop(_ tab: PlayingTab, by action: TabAction) {
        guard case .tabs(let maker, _) = state, maker.tabs.contains(tab) else { return }
        // Something else has started since the button appeared.
        if action == .pause, !canPause(maker) { return findTabs(maker, note: nil) }
        run(.working(maker, action)) { model, turn in
            let result: SoundStopped? = switch action {
            case .pause: await model.pauseOrMute(tab)
            case .mute: await model.browser.mute(tab) ? .muted(tab) : nil
            case .close: await model.browser.close(tab) ? .closed(tab) : nil
            }
            guard model.isCurrent(turn) else { return }
            let left = await model.withTabs(maker)
            guard model.isCurrent(turn) else { return }
            // It has quit, or everything went quiet by itself.
            if result == nil, left.tabs.isEmpty, !model.inspector.playingNow().values.contains(where: { $0.quitTarget == maker.browser }) { return model.reset() }
            if let result { model.state = left.tabs.isEmpty ? .stopped(result) : .tabs(left, note: nil) }
            else { model.state = .tabs(left, note: Labels.couldNotStop(tab, action)) }
        }
    }
    private func pauseOrMute(_ tab: PlayingTab) async -> SoundStopped? {
        let before = Set(inspector.playingNow().keys)
        await browser.pressPlayPause()
        for _ in 0..<25 {
            try? await Task.sleep(for: tick)
            guard !Task.isCancelled else { return nil }
            if await browser.isQuiet(tab) { return .paused(tab) }
            // The key started another player instead. Take it back.
            let isNew = !Set(inspector.playingNow().keys).isSubset(of: before)
            let hasCompany = await browser.hasCompany(tab)
            if isNew || hasCompany { await browser.pressPlayPause(); break }
        }
        guard tab.canMute, await browser.mute(tab) else { return nil }
        return .mutedInstead(tab)
    }

    public func showTab(_ tab: PlayingTab) {
        guard case .tabs(let maker, _) = state else { return }
        Task { [browser, quitter] in await browser.show(tab); if let id = maker.browser { _ = await quitter.show(id) } }
    }

    // MARK: Quitting the browser

    public func quit() {
        let maker: SoundMaker
        switch state { case .tabs(let m, _), .needsPermission(let m): maker = m; default: return }
        guard let blocker = maker.blocker, let target = maker.browser else { return }
        run(.waiting(blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, maker, turn) }
            let exited = await model.quitter.waitThroughStages(target) { stage in
                guard model.isCurrent(turn) else { return false }
                model.state = .waiting(blocker, stage: stage)
                return true
            }
            if exited, model.isCurrent(turn) { model.state = .stopped(.quit(blocker.displayName)) }
        }
    }
    /// Only after a polite request has been left unanswered, and only when the user confirmed it.
    public func forceQuit(userConfirmed: Bool) {
        guard userConfirmed, case .waiting(let blocker, .canForce) = state, let target = blocker.quitTarget else { return }
        run(.waiting(blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.forceQuit(target, userConfirmed: userConfirmed) } catch ProcessActionError.alreadyGone {} catch { if model.isCurrent(turn) { model.reset() }; return }
            let exited = await model.quitter.waitForExit(target, timeout: .seconds(5))
            guard model.isCurrent(turn) else { return }
            if exited { model.state = .stopped(.quit(blocker.displayName)) } else { model.reset() }
        }
    }
    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }
    public func reset() { become(.idle); refresh() }

    private func explain(_ error: any Error, _ maker: SoundMaker, _ turn: Int) {
        guard isCurrent(turn) else { return }
        if case ProcessActionError.changed = error { return reset() }
        state = .tabs(maker, note: Sentences.couldNotAsk)
    }

    private func isCurrent(_ turn: Int) -> Bool { turn == self.turn }
    private func become(_ new: SoundState) { task?.cancel(); turn += 1; state = new }
    private func run(_ first: SoundState, _ work: @escaping @MainActor (SoundModel, Int) async -> Void) {
        become(first)
        let turn = turn
        task = Task { [weak self] in if let self { await work(self, turn) } }
    }
}
