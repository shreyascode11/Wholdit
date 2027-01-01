import Combine
import Foundation

public enum MemoryState: Sendable {
    case idle
    /// `after` is an app that has just closed.
    case measuring(after: MemoryUse?)
    /// All of them, or the one that was picked from the list.
    case shown(MemoryReport, MemoryUse?, note: String?)
    case waiting(MemoryReport, MemoryUse, Blocker, stage: WaitStage)
    /// It closed, and macOS says that the memory is fine.
    case released(String, MemoryReport)

    public var isIdle: Bool { if case .idle = self { true } else { false } }
    public var isMeasuring: Bool { if case .measuring = self { true } else { false } }
    public var isReleased: Bool { if case .released = self { true } else { false } }
    public var waitStage: WaitStage? { if case .waiting(_, _, _, let stage) = self { stage } else { nil } }
    public var note: String? { if case .shown(_, _, let note) = self { note } else { nil } }
    public var report: MemoryReport? { switch self { case .shown(let r, _, _), .waiting(let r, _, _, _), .released(_, let r): r; case .idle, .measuring: nil } }
    /// Whom the buttons are for. Nobody until one is picked: the biggest isn't to blame for being big.
    public var use: MemoryUse? { switch self { case .shown(_, let picked, _): picked; case .waiting(_, let use, _, _): use; case .measuring(let use): use; case .idle, .released: nil } }
    public var mood: Mood {
        switch self {
        case .idle: .idle
        case .measuring(let after): after == nil ? .looking : .working
        case .shown(let r, _, let note): r.pressure == nil || note != nil || r.isHigh && r.uses.isEmpty ? .sorry : r.isHigh ? .found : .idle
        case .waiting: .working
        case .released: .popped
        }
    }
}

/// What the "Memory" card shows, and the only code that moves between its states.
@MainActor public final class MemoryModel: ObservableObject {
    @Published public internal(set) var state: MemoryState = .idle
    /// It ends with the window.
    public var isShown = false { didSet { if !isShown, oldValue, state.waitStage == nil { reset() } } }

    private let inspector: MemoryInspector
    private let quitter: any ProcessQuitting
    /// macOS needs a moment to notice that there is room again, and an app that comes back does so within a moment, too.
    private let recheck: Span, tries: Int
    /// How long "is" is true.
    private let staysTrue: Span
    private var turn = 0
    private var task: Task<Void, Never>?
    private var measuring: Task<MemoryReport, Never>?
    private var ageing: Task<Void, Never>?

    public convenience init() { self.init(inspector: MemoryInspector(), quitter: ProcessActions(), recheck: .seconds(1), tries: 10, staysTrue: .seconds(20)) }
    init(inspector: MemoryInspector, quitter: any ProcessQuitting, recheck: Span, tries: Int, staysTrue: Span) { self.inspector = inspector; self.quitter = quitter; self.recheck = recheck; self.tries = tries; self.staysTrue = staysTrue }

    // MARK: What the user can do

    public func check() {
        run(.measuring(after: nil)) { model, turn in
            let report = await model.measure()
            if model.isCurrent(turn) { model.show(report) }
        }
    }
    public func open(_ use: MemoryUse) { if case .shown(let report, _, _) = state { become(.shown(report, use, note: nil)); age(report) } }
    /// From one app to the list, and from there to the start screen.
    public func back() { if case .shown(let report, .some, _) = state { become(.shown(report, nil, note: nil)); age(report) } else { reset() } }
    public func reset() { become(.idle) }

    public var quitTarget: ProcessIdentity? { state.use?.quitTarget }
    public func show() { if let use = state.use, use.blocker?.canBeShown == true, let app = use.quitTarget { show(app) } }
    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }

    public func quit() {
        guard case .shown(let report, _, _) = state, let use = state.use, let blocker = use.blocker, let target = use.quitTarget else { return }
        let start = UInt64(Date().timeIntervalSince1970)
        run(.waiting(report, use, blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, report, use, turn) }
            let exited = await model.quitter.waitThroughStages(target) { stage in
                guard model.isCurrent(turn) else { return false }
                if model.state.waitStage != stage { model.state = .waiting(report, use, blocker, stage: stage) }
                return true
            }
            if exited { await model.verify(use, from: report.pressure, since: start, turn) }
        }
    }
    /// Only after a polite request has been left unanswered, and only when the user confirmed it.
    public func forceQuit(userConfirmed: Bool) {
        guard userConfirmed, case .waiting(let report, let use, let blocker, .canForce) = state, let target = use.quitTarget else { return }
        let start = UInt64(Date().timeIntervalSince1970)
        run(.waiting(report, use, blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.forceQuit(target, userConfirmed: userConfirmed) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, report, use, turn) }
            if await model.quitter.waitForExit(target, timeout: .seconds(5)) { await model.verify(use, from: report.pressure, since: start, turn) } else if model.isCurrent(turn) { model.state = .waiting(report, use, blocker, stage: .canForce) }
        }
    }
    public func stopWaiting() { if case .waiting(let report, let use, _, _) = state { become(.shown(report.aged, use, note: nil)) } }

    // MARK: Steps

    /// One at a time: a new one starts when the one before has really ended.
    private func measure() async -> MemoryReport {
        let old = measuring
        old?.cancel()
        let new = Task { [inspector] in
            _ = await old?.value
            return Task.isCancelled ? MemoryReport(nil) : await inspector.look()
        }
        measuring = new
        return await new.value
    }
    private func show(_ report: MemoryReport, note: String? = nil, picked: MemoryUse? = nil) { state = .shown(report, picked, note: note); age(report) }
    /// The card can stay open for a long time.
    private func age(_ report: MemoryReport) {
        ageing?.cancel()
        guard report.pressure != nil, !report.isOld else { return }
        ageing = Task { [weak self, staysTrue] in
            guard (try? await Task.sleep(for: staysTrue)) != nil, let self, case .shown(let report, let picked, let note) = self.state else { return }
            self.state = .shown(report.aged, picked, note: note)
        }
    }

    private func verify(_ use: MemoryUse, from old: MemoryPressure?, since: UInt64, _ turn: Int) async {
        guard isCurrent(turn) else { return }
        guard isShown else { return reset() } // nobody is looking any more
        state = .measuring(after: use)
        try? await Task.sleep(for: recheck)
        for _ in 1..<tries where isCurrent(turn) && !inspector.isFine() { try? await Task.sleep(for: recheck) }
        guard isCurrent(turn) else { return }
        let now = await measure(), name = use.blocker?.displayName ?? ""
        guard isCurrent(turn) else { return }
        if let again = inspector.cameBack(use, in: now, since: since) { return show(now, note: Sentences.heatAgain(name), picked: again) }
        // Only what macOS says counts, and not how much the app had.
        if now.pressure == .normal { state = .released(name, now) } else { show(now, note: Sentences.memoryClosed(name, from: old, to: now.pressure)) }
    }
    private func explain(_ error: any Error, _ report: MemoryReport, _ use: MemoryUse, _ turn: Int) {
        guard isCurrent(turn) else { return }
        if case ProcessActionError.changed = error { return check() }
        state = .shown(report.aged, use, note: Sentences.couldNotAsk)
    }

    private func isCurrent(_ turn: Int) -> Bool { turn == self.turn }
    private func become(_ new: MemoryState) { task?.cancel(); measuring?.cancel(); ageing?.cancel(); turn += 1; state = new }
    private func run(_ first: MemoryState, _ work: @escaping @MainActor (MemoryModel, Int) async -> Void) {
        become(first)
        let turn = turn
        task = Task { [weak self] in if let self { await work(self, turn) } }
    }
}
