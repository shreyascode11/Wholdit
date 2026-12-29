import Combine
import Foundation

public enum ShortcutState: Sendable {
    case idle
    /// Up to ten seconds, because a password takes a moment, too. `after` is an app that has just closed, when that wasn't enough.
    case looking(after: String?)
    case shown(ShortcutAnswer, note: String?)
    case waiting(Blocker, stage: WaitStage)
    case checking(Blocker)
    /// It was stuck, and a new look saw that it's off. With the name of the app that Wholdit has closed for it.
    case released(String?)

    public var isIdle: Bool { if case .idle = self { true } else { false } }
    public var isLooking: Bool { if case .looking = self { true } else { false } }
    public var isReleased: Bool { if case .released = self { true } else { false } }
    public var waitStage: WaitStage? { if case .waiting(_, let stage) = self { stage } else { nil } }
    public var note: String? { if case .shown(_, let note) = self { note } else { nil } }
    public var mood: Mood {
        switch self {
        case .idle, .shown(.free, _), .shown(.inFront, _): .idle
        case .looking: .looking
        case .shown(.stuck(let holder), let note): note == nil && holder.blocker != nil ? .found : .sorry
        case .waiting, .checking: .working
        case .released: .popped
        }
    }
}

/// What the "Shortcuts Not Working" card shows, and the only code that moves between its states.
@MainActor public final class ShortcutModel: ObservableObject {
    @Published public internal(set) var state: ShortcutState = .idle
    /// For the start screen: only what is really stuck.
    @Published public internal(set) var stuck: SecureHolder?
    /// Nothing is read while the window is closed.
    public var isShown = false { didSet { if isShown != oldValue { isShown ? watch() : stop() } } }

    private let inspector: ShortcutInspector
    private let quitter: any ProcessQuitting
    /// An app that comes back does so within a moment.
    private let recheck: Span
    private let pause, quickPause: Span
    private var rule = SecureInputRule()
    private var verdict = SecureInputRule.Verdict.off
    private var watching: Task<Void, Never>?
    private var turn = 0
    private var task: Task<Void, Never>?
    /// The first look of a check, before Wholdit came to the front, and who was in front then.
    private var first: (time: TimeInterval, wasOn: Bool, wasInFront: Blocker?)?
    /// A password field lets go within a tenth of a second when Wholdit comes to the front, which takes a moment itself.
    private static let fieldLetsGo: TimeInterval = 1
    private var inFrontSince: TimeInterval?
    private var comeToFront: (() -> Void)?, goBack: (() -> Void)?

    public convenience init() { self.init(inspector: ShortcutInspector(), quitter: ProcessActions(), recheck: .seconds(1), pause: .seconds(1), quickPause: .milliseconds(250)) }
    init(inspector: ShortcutInspector, quitter: any ProcessQuitting, recheck: Span, pause: Span, quickPause: Span) {
        self.inspector = inspector; self.quitter = quitter; self.recheck = recheck; self.pause = pause; self.quickPause = quickPause
    }

    // MARK: What the user can do

    /// `comeToFront` makes Wholdit the app in front, which is what tells a password field from something stuck.
    /// It's only called when Secure Input is on. `goBack` gives the front back to the user's app when the answer is there.
    public func check(comeToFront: (() -> Void)? = nil, goBack: (() -> Void)? = nil) {
        startLooking(after: nil)
        (self.comeToFront, self.goBack) = (comeToFront, goBack)
        watch()
    }
    /// From the start screen, where it's known already.
    public func open() { if let stuck { become(.shown(.stuck(stuck), note: nil)) } }

    private var holder: Blocker? { if case .shown(.stuck(let holder), _) = state { holder.blocker } else { nil } }
    /// Terminal has a switch for it in its menu, and quitting it would close all its windows.
    public var quitTarget: ProcessIdentity? { holder.flatMap { Labels.isTerminal($0) ? nil : $0.quitTarget } }
    /// Leaving the password field there is often enough. The card notices.
    public func show() { if let holder, holder.canBeShown, let app = holder.quitTarget { show(app) } }
    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }

    public func quit() {
        guard let blocker = holder, let target = quitTarget else { return }
        run(.waiting(blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, blocker, turn) }
            let exited = await model.quitter.waitThroughStages(target) { stage in
                guard model.isCurrent(turn) else { return false }
                if model.state.waitStage != stage { model.state = .waiting(blocker, stage: stage) }
                return true
            }
            if exited { await model.verify(blocker, turn) }
        }
    }
    /// Only after a polite request has been left unanswered, and only when the user confirmed it.
    public func forceQuit(userConfirmed: Bool) {
        guard userConfirmed, case .waiting(let blocker, .canForce) = state, let target = blocker.quitTarget else { return }
        run(.waiting(blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.forceQuit(target, userConfirmed: userConfirmed) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, blocker, turn) }
            if await model.quitter.waitForExit(target, timeout: .seconds(5)) { await model.verify(blocker, turn) } else if model.isCurrent(turn) { model.state = .waiting(blocker, stage: .canForce) }
        }
    }
    public func stopWaiting() { if case .waiting(let blocker, _) = state { become(.shown(.stuck(.app(blocker)), note: nil)) } }
    public func reset() { become(.idle) }

    // MARK: Watching

    private func watch() {
        watching?.cancel()
        guard isShown else { return }
        watching = Task { [weak self, inspector] in
            while !Task.isCancelled {
                let sample = await inspector.look()
                guard !Task.isCancelled, let self else { return }
                self.take(sample)
                try? await Task.sleep(for: self.state.isLooking ? self.quickPause : self.pause)
            }
        }
    }
    private func stop() {
        watching?.cancel()
        (rule, verdict, stuck) = (SecureInputRule(), .off, nil)
        switch state { case .waiting, .checking: break; default: become(.idle) }
    }

    private func take(_ sample: SecureInputSample) {
        let new = rule.add(sample), isNew = new != verdict
        verdict = new
        if isNew { if case .stuck(let holder) = new { stuck = inspector.name(holder) } else if stuck != nil { stuck = nil } }
        switch state {
        case .looking(let after): look(sample, after)
        case .shown(.stuck, let note):
            if new == .off { become(.released(nil)) } else if let stuck { if isNew { state = .shown(.stuck(stuck), note: note) } } else { startLooking(after: nil) }
        default: break
        }
    }

    private func look(_ sample: SecureInputSample, _ after: String?) {
        let isFirst = first == nil, start = first?.time ?? sample.time
        if isFirst { first = (sample.time, sample.isOn, sample.isOn && sample.front == .holder ? inspector.name(sample.holder).blocker : nil) }
        if case .inFront = verdict { inFrontSince = inFrontSince ?? sample.time } else { inFrontSince = nil }
        switch verdict {
        case .off:
            if let after { return become(.released(after)) }
            guard let first, first.wasOn else { return become(.shown(.free, note: nil)) }
            // It went off just when Wholdit came to the front, so the app that was in front had it. Any later, and it could have been anyone.
            if let app = first.wasInFront, sample.time - start <= Self.fieldLetsGo { become(.shown(.inFront(app, stillOn: false), note: nil)) } else { become(.released(nil)) }
        case .stuck: if let stuck { become(.shown(.stuck(stuck), note: after.map(Sentences.shortcutsStillBlocked))) }
        case .inFront(let holder):
            // The user is typing somewhere else, so it can't be told.
            if let since = inFrontSince, sample.time - since >= SecureInputRule.longestPause { return become(.shown(.inFront(inspector.name(holder).blocker, stillOn: true), note: after.map(Sentences.shortcutsStillBlocked))) }
        case .watching:
            if sample.time - start >= SecureInputRule.longEnough * 2 { return become(.shown(.inFront(nil, stillOn: true), note: after.map(Sentences.shortcutsStillBlocked))) }
        }
        if isFirst, state.isLooking { comeToFront?() }
    }

    // MARK: Steps

    private func startLooking(after name: String?) { become(.looking(after: name)); (first, inFrontSince) = (nil, nil) }

    private func verify(_ blocker: Blocker, _ turn: Int) async {
        guard isCurrent(turn) else { return }
        state = .checking(blocker)
        try? await Task.sleep(for: recheck)
        let sample = await inspector.look()
        guard isCurrent(turn) else { return }
        if sample.isOn { startLooking(after: blocker.displayName) } else { (rule, verdict, stuck) = (SecureInputRule(), .off, nil); become(.released(blocker.displayName)) }
    }
    private func explain(_ error: any Error, _ blocker: Blocker, _ turn: Int) {
        guard isCurrent(turn) else { return }
        if case ProcessActionError.changed = error { return startLooking(after: nil) }
        state = .shown(.stuck(.app(blocker)), note: Sentences.couldNotAsk)
    }

    private func isCurrent(_ turn: Int) -> Bool { turn == self.turn }
    private func become(_ new: ShortcutState) {
        let wasLooking = state.isLooking
        task?.cancel(); turn += 1; state = new
        if wasLooking, !new.isLooking { goBack?(); (comeToFront, goBack) = (nil, nil) }
    }
    private func run(_ first: ShortcutState, _ work: @escaping @MainActor (ShortcutModel, Int) async -> Void) {
        become(first)
        let turn = turn
        task = Task { [weak self] in if let self { await work(self, turn) } }
    }
}
