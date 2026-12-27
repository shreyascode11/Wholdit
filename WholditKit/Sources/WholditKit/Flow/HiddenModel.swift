import Foundation
import Combine

public enum HiddenState: Sendable {
    case idle
    case shown(HiddenApp, note: String?)
    case waiting(HiddenApp, stage: WaitStage)
    /// It really closed.
    case closed(String)

    public var isIdle: Bool { if case .idle = self { true } else { false } }
    public var isClosed: Bool { if case .closed = self { true } else { false } }
    public var waitStage: WaitStage? { if case .waiting(_, let stage) = self { stage } else { nil } }
    public var note: String? { if case .shown(_, let note) = self { note } else { nil } }
    public var mood: Mood {
        switch self {
        case .idle: .idle
        case .shown(_, let note): note == nil ? .found : .sorry
        case .waiting: .working
        case .closed: .popped
        }
    }
}

/// What the "running without a window" screens show, and the only code that moves between them.
@MainActor public final class HiddenModel: ObservableObject {
    @Published public internal(set) var state: HiddenState = .idle
    /// `nil` until the first look is done.
    @Published public internal(set) var report: HiddenReport?

    @Published public private(set) var isRemovingDots = false
    /// Those that macOS went on listing.
    @Published public internal(set) var stubborn: [EndedApp] = []

    private let inspector: HiddenInspector
    private let quitter: any ProcessQuitting
    /// A copy that is started again comes back within a moment.
    private let recheck: Span
    private var turn = 0
    private var task: Task<Void, Never>?
    private var looking: Task<Void, Never>?

    public convenience init() { self.init(inspector: HiddenInspector(), quitter: ProcessActions(), recheck: .seconds(1)) }
    init(inspector: HiddenInspector, quitter: any ProcessQuitting, recheck: Span) { self.inspector = inspector; self.quitter = quitter; self.recheck = recheck }

    public func refresh() {
        looking?.cancel()
        looking = Task { [weak self, inspector] in
            let report = await inspector.look()
            if !Task.isCancelled { self?.report = report }
        }
    }

    // MARK: What the user can do

    public func open(_ app: HiddenApp) { become(.shown(app, note: nil)) }

    public func quit() {
        guard case .shown(let app, _) = state, let target = app.blocker.quitTarget else { return }
        run(.waiting(app, stage: .asked)) { model, turn in
            let before = model.others()
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, app, turn) }
            let exited = await model.quitter.waitThroughStages(target) { stage in
                guard model.isCurrent(turn) else { return false }
                if model.state.waitStage != stage { model.state = .waiting(app, stage: stage) }
                return true
            }
            if exited { await model.verify(app, before, turn) }
        }
    }

    /// Only after a polite request has been left unanswered, and only when the user confirmed it.
    public func forceQuit(userConfirmed: Bool) {
        guard userConfirmed, case .waiting(let app, .canForce) = state, let target = app.blocker.quitTarget else { return }
        run(.waiting(app, stage: .asked)) { model, turn in
            let before = model.others()
            do { try await model.quitter.forceQuit(target, userConfirmed: userConfirmed) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, app, turn) }
            if await model.quitter.waitForExit(target, timeout: .seconds(5)) { await model.verify(app, before, turn) } else if model.isCurrent(turn) { model.state = .waiting(app, stage: .canForce) }
        }
    }

    /// For apps that macOS closed by itself. Nothing is ended: there is no program any more.
    public func removeDots(_ apps: [EndedApp]) {
        guard !isRemovingDots else { return }
        isRemovingDots = true
        stubborn = []
        Task { [weak self, quitter] in
            for app in apps {
                let isGone = await quitter.removeDot(app)
                guard let self else { return }
                if isGone { self.report?.ended.removeAll { $0 == app } } else { self.stubborn.append(app) }
            }
            self?.isRemovingDots = false
        }
    }

    public func stopWaiting() { if case .waiting(let app, _) = state { become(.shown(app, note: nil)) } }
    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }
    public func reset() { become(.idle); stubborn = []; refresh() }

    // MARK: Steps

    private func others() -> Set<ProcessIdentity> { Set((inspector.invisibleCopies() ?? []).compactMap(\.blocker.quitTarget)) }

    /// It is gone, but whoever uses an invisible copy may start the next one.
    private func verify(_ app: HiddenApp, _ before: Set<ProcessIdentity>, _ turn: Int) async {
        guard isCurrent(turn) else { return }
        let name = app.blocker.displayName
        report = report.map { HiddenReport(apps: $0.apps.filter { $0.id != app.id }, isReliable: $0.isReliable, ended: $0.ended) }
        if app.blocker.isInvisible {
            try? await Task.sleep(for: recheck)
            guard isCurrent(turn) else { return }
            let new = inspector.invisibleCopies()?.first { $0.blocker.bundlePath == app.blocker.bundlePath && $0.blocker.quitTarget.map(before.contains) == false }
            if let new { return state = .shown(new, note: Sentences.hiddenAgain(name)) }
        }
        state = .closed(name)
    }

    private func explain(_ error: any Error, _ app: HiddenApp, _ turn: Int) {
        guard isCurrent(turn) else { return }
        if case ProcessActionError.changed = error { return reset() } // the list shows who it is now
        state = .shown(app, note: Sentences.couldNotAsk)
    }

    private func isCurrent(_ turn: Int) -> Bool { turn == self.turn }
    private func become(_ new: HiddenState) { task?.cancel(); turn += 1; state = new }
    private func run(_ first: HiddenState, _ work: @escaping @MainActor (HiddenModel, Int) async -> Void) {
        become(first)
        let turn = turn
        task = Task { [weak self] in if let self { await work(self, turn) } }
    }
}
