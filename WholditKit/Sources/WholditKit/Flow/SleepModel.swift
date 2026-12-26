import Foundation
import Observation

public enum SleepState: Sendable {
    case idle
    case held(SleepHolder, note: String?)
    case waiting(SleepHolder, stage: WaitStage)
    case checking(SleepHolder)
    /// It closed, and a new look didn't find it any more. The report says what is left.
    case released(String, SleepReport)

    public var isIdle: Bool { if case .idle = self { true } else { false } }
    public var isReleased: Bool { if case .released = self { true } else { false } }
    public var waitStage: WaitStage? { if case .waiting(_, let stage) = self { stage } else { nil } }
    public var note: String? { if case .held(_, let note) = self { note } else { nil } }
    public var mood: Mood {
        switch self {
        case .idle: .idle
        case .held(_, let note): note == nil ? .found : .sorry
        case .waiting, .checking: .working
        case .released: .popped
        }
    }
}

/// What the "keeping your Mac awake" screens show, and the only code that moves between them.
@MainActor @Observable public final class SleepModel {
    public internal(set) var state: SleepState = .idle
    /// `nil` until the first look is done.
    public internal(set) var report: SleepReport?

    private let inspector: SleepInspector
    private let quitter: any ProcessQuitting
    /// An app that comes back does so within a moment.
    private let recheck: Duration
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var looking: Task<Void, Never>?

    public convenience init() { self.init(inspector: SleepInspector(), quitter: ProcessActions(), recheck: .seconds(1)) }
    init(inspector: SleepInspector, quitter: any ProcessQuitting, recheck: Duration) { self.inspector = inspector; self.quitter = quitter; self.recheck = recheck }

    public func refresh() {
        looking?.cancel()
        looking = Task { [weak self, inspector] in
            let report = await inspector.look()
            if !Task.isCancelled { self?.report = report }
        }
    }

    // MARK: What the user can do

    public func open(_ holder: SleepHolder) { become(.held(holder, note: nil)) }

    public func quit() {
        guard case .held(let holder, _) = state, let target = holder.blocker.quitTarget else { return }
        run(.waiting(holder, stage: .asked)) { model, turn in
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, holder, turn) }
            let exited = await model.quitter.waitThroughStages(target) { stage in
                guard model.isCurrent(turn) else { return false }
                if model.state.waitStage != stage { model.state = .waiting(holder, stage: stage) }
                return true
            }
            if exited { await model.verify(holder, turn) }
        }
    }

    /// Only after a polite request has been left unanswered, and only when the user confirmed it.
    public func forceQuit(userConfirmed: Bool) {
        guard userConfirmed, case .waiting(let holder, .canForce) = state, let target = holder.blocker.quitTarget else { return }
        run(.waiting(holder, stage: .asked)) { model, turn in
            do { try await model.quitter.forceQuit(target, userConfirmed: userConfirmed) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, holder, turn) }
            _ = await model.quitter.waitForExit(target, timeout: .seconds(5))
            await model.verify(holder, turn)
        }
    }

    public func stopWaiting() { if case .waiting(let holder, _) = state { become(.held(holder, note: nil)) } }
    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }
    public func reset() { become(.idle); refresh() }

    // MARK: Steps

    private func verify(_ holder: SleepHolder, _ turn: Int) async {
        guard isCurrent(turn) else { return }
        state = .checking(holder)
        try? await Task.sleep(for: recheck)
        let now = await inspector.look()
        guard isCurrent(turn) else { return }
        report = now
        let name = holder.blocker.displayName
        if !now.isReliable { state = .held(holder, note: Sentences.sleepNotSure(name)) }
        else if let again = now.mine.first(where: { $0.blocker.displayName == name && $0.blocker.bundlePath == holder.blocker.bundlePath }) { state = .held(again, note: Sentences.sleepAgain(name)) }
        else { state = .released(name, now) }
    }

    private func explain(_ error: any Error, _ holder: SleepHolder, _ turn: Int) {
        guard isCurrent(turn) else { return }
        if case ProcessActionError.changed = error { return reset() } // the list shows who it is now
        state = .held(holder, note: Sentences.couldNotAsk)
    }

    private func isCurrent(_ turn: Int) -> Bool { turn == self.turn }
    private func become(_ new: SleepState) { task?.cancel(); turn += 1; state = new }
    private func run(_ first: SleepState, _ work: @escaping @MainActor (SleepModel, Int) async -> Void) {
        become(first)
        let turn = turn
        task = Task { [weak self] in if let self { await work(self, turn) } }
    }
}
