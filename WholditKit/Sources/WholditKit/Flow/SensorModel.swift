import class AppKit.NSWorkspace
import Combine
import Foundation

public enum SensorState: Sendable {
    case idle
    case shown(SensorUse, note: String?)
    case waiting(SensorUse, Blocker, stage: WaitStage)
    case checking(SensorUse)
    /// It closed, and a new look didn't find it any more. The report says what is still on.
    case released(SensorUse, SensorReport)

    public var isIdle: Bool { if case .idle = self { true } else { false } }
    public var isReleased: Bool { if case .released = self { true } else { false } }
    public var waitStage: WaitStage? { if case .waiting(_, _, let stage) = self { stage } else { nil } }
    public var note: String? { if case .shown(_, let note) = self { note } else { nil } }
    public var mood: Mood {
        switch self {
        case .idle: .idle
        case .shown(let use, let note): note == nil && use.blocker != nil ? .found : .sorry
        case .waiting, .checking: .working
        case .released: .popped
        }
    }
}

/// What the camera, microphone and screen cards show, and the only code that moves between them.
@MainActor public final class SensorModel: ObservableObject {
    @Published public internal(set) var state: SensorState = .idle
    /// `nil` until the first look is done.
    @Published public internal(set) var report: SensorReport?

    private let inspector: SensorInspector
    private let quitter: any ProcessQuitting
    /// An app that comes back does so within a moment.
    private let recheck: Span
    private var turn = 0
    private var task: Task<Void, Never>?
    private var looking: Task<Void, Never>?
    private var quietTicks = 0

    public convenience init() { self.init(inspector: SensorInspector(), quitter: ProcessActions(), recheck: .seconds(1)) }
    init(inspector: SensorInspector, quitter: any ProcessQuitting, recheck: Span) { self.inspector = inspector; self.quitter = quitter; self.recheck = recheck }

    /// Not again while a look goes on: the first one reads a whole day.
    public func refresh() {
        guard looking == nil else { return }
        quietTicks = 0
        looking = Task { [weak self, inspector] in
            let report = await inspector.look()
            self?.report = report
            self?.looking = nil
        }
    }
    /// Every ten seconds while the window is open. As long as nothing is on, the log is read only every third time.
    public func tick() {
        quietTicks += 1
        if report?.uses.isEmpty != true || inspector.cameraIsOn() == true || quietTicks >= 3 { refresh() }
    }

    // MARK: What the user can do

    public func open(_ use: SensorUse) { become(.shown(use, note: nil)) }

    public func quit() {
        guard case .shown(let use, _) = state, let blocker = use.blocker, let target = blocker.quitTarget else { return }
        run(.waiting(use, blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, use, turn) }
            let exited = await model.quitter.waitThroughStages(target) { stage in
                guard model.isCurrent(turn) else { return false }
                if model.state.waitStage != stage { model.state = .waiting(use, blocker, stage: stage) }
                return true
            }
            if exited { await model.verify(use, turn) }
        }
    }

    /// Only after a polite request has been left unanswered, and only when the user confirmed it.
    public func forceQuit(userConfirmed: Bool) {
        guard userConfirmed, case .waiting(let use, let blocker, .canForce) = state, let target = blocker.quitTarget else { return }
        run(.waiting(use, blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.forceQuit(target, userConfirmed: userConfirmed) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, use, turn) }
            if await model.quitter.waitForExit(target, timeout: .seconds(5)) { await model.verify(use, turn) } else if model.isCurrent(turn) { model.state = .waiting(use, blocker, stage: .canForce) }
        }
    }

    public func stopWaiting() { if case .waiting(let use, _, _) = state { become(.shown(use, note: nil)) } }
    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }
    public func openSettings(_ sensor: Sensor) { NSWorkspace.shared.open(Labels.sensorSettings(sensor)) }
    public func reset() { become(.idle); refresh() }

    // MARK: Steps

    private func verify(_ use: SensorUse, _ turn: Int) async {
        guard isCurrent(turn) else { return }
        state = .checking(use)
        try? await Task.sleep(for: recheck)
        let now = await inspector.look()
        guard isCurrent(turn) else { return }
        report = now
        if !now.isReliable { return state = .shown(use, note: Sentences.sensorNotSure(use)) }
        if let again = now.on.first(where: { $0.blocker != nil && $0.blocker?.bundlePath == use.blocker?.bundlePath && $0.blocker?.displayName == use.blocker?.displayName }) {
            state = .shown(again, note: Sentences.sensorAgain(again))
        } else { state = .released(use, now) }
    }

    private func explain(_ error: any Error, _ use: SensorUse, _ turn: Int) {
        guard isCurrent(turn) else { return }
        if case ProcessActionError.changed = error { return reset() } // the list shows who it is now
        state = .shown(use, note: Sentences.couldNotAsk)
    }

    private func isCurrent(_ turn: Int) -> Bool { turn == self.turn }
    private func become(_ new: SensorState) { task?.cancel(); turn += 1; state = new }
    private func run(_ first: SensorState, _ work: @escaping @MainActor (SensorModel, Int) async -> Void) {
        become(first)
        let turn = turn
        task = Task { [weak self] in if let self { await work(self, turn) } }
    }
}
