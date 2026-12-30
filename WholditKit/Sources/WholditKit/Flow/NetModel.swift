import Combine
import Foundation

public enum NetState: Sendable {
    case idle
    /// For five seconds. `after` is an app that has just closed.
    case measuring(after: NetUse?)
    /// All of them, or the one that was picked from the list.
    case shown(NetReport, NetUse?, note: String?)
    case waiting(NetReport, NetUse, Blocker, stage: WaitStage)
    /// It closed, and a new look didn't find it any more.
    case released(String, NetReport)

    public var isIdle: Bool { if case .idle = self { true } else { false } }
    public var isMeasuring: Bool { if case .measuring = self { true } else { false } }
    public var isReleased: Bool { if case .released = self { true } else { false } }
    public var waitStage: WaitStage? { if case .waiting(_, _, _, let stage) = self { stage } else { nil } }
    public var note: String? { if case .shown(_, _, let note) = self { note } else { nil } }
    public var report: NetReport? { switch self { case .shown(let r, _, _), .waiting(let r, _, _, _), .released(_, let r): r; case .idle, .measuring: nil } }
    /// Whom the buttons are for.
    public var use: NetUse? { switch self { case .shown(let r, let picked, _): picked ?? r.leader; case .waiting(_, let use, _, _): use; case .measuring(let use): use; case .idle, .released: nil } }
    public var mood: Mood {
        switch self {
        case .idle: .idle
        case .measuring(let after): after == nil ? .looking : .working
        case .shown(let r, _, let note): !r.isReliable || note != nil ? .sorry : r.uses.isEmpty ? .idle : use.map { $0.blocker == nil ? .sorry : .found } ?? .idle
        case .waiting: .working
        case .released: .popped
        }
    }
}

/// What the "Internet Use" card shows, and the only code that moves between its states.
@MainActor public final class NetModel: ObservableObject {
    @Published public internal(set) var state: NetState = .idle
    /// Measuring costs a lot, so it ends with the window.
    public var isShown = false { didSet { if !isShown, oldValue, state.waitStage == nil { reset() } } }

    private let inspector: NetInspector
    private let quitter: any ProcessQuitting
    /// An app that comes back does so within a moment.
    private let recheck: Span
    /// How long "right now" is true.
    private let staysTrue: Span
    private var turn = 0
    private var task: Task<Void, Never>?
    private var measuring: Task<NetReport, Never>?
    private var ageing: Task<Void, Never>?

    public convenience init() { self.init(inspector: NetInspector(), quitter: ProcessActions(), recheck: .seconds(1), staysTrue: .seconds(20)) }
    init(inspector: NetInspector, quitter: any ProcessQuitting, recheck: Span, staysTrue: Span) { self.inspector = inspector; self.quitter = quitter; self.recheck = recheck; self.staysTrue = staysTrue }

    // MARK: What the user can do

    public func check() {
        run(.measuring(after: nil)) { model, turn in
            let report = await model.measure()
            if model.isCurrent(turn) { model.show(report) }
        }
    }
    public func open(_ use: NetUse) { if case .shown(let report, _, _) = state { become(.shown(report, use, note: nil)); age(report) } }
    /// From one app to the list, and from there to the start screen.
    public func back() { if case .shown(let report, .some, _) = state { become(.shown(report, nil, note: nil)); age(report) } else { reset() } }
    public func reset() { become(.idle) }

    public var quitTarget: ProcessIdentity? { state.use?.blocker?.quitTarget }
    public func show() { if let b = state.use?.blocker, b.canBeShown, let app = b.quitTarget { show(app) } }
    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }

    public func quit() {
        guard case .shown(let report, _, _) = state, let use = state.use, let blocker = use.blocker, let target = blocker.quitTarget else { return }
        run(.waiting(report, use, blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, report, use, turn) }
            let exited = await model.quitter.waitThroughStages(target) { stage in
                guard model.isCurrent(turn) else { return false }
                if model.state.waitStage != stage { model.state = .waiting(report, use, blocker, stage: stage) }
                return true
            }
            if exited { await model.verify(use, turn) }
        }
    }
    /// Only after a polite request has been left unanswered, and only when the user confirmed it.
    public func forceQuit(userConfirmed: Bool) {
        guard userConfirmed, case .waiting(let report, let use, let blocker, .canForce) = state, let target = blocker.quitTarget else { return }
        run(.waiting(report, use, blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.forceQuit(target, userConfirmed: userConfirmed) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, report, use, turn) }
            if await model.quitter.waitForExit(target, timeout: .seconds(5)) { await model.verify(use, turn) } else if model.isCurrent(turn) { model.state = .waiting(report, use, blocker, stage: .canForce) }
        }
    }
    public func stopWaiting() { if case .waiting(let report, let use, _, _) = state { become(.shown(report.aged, use, note: nil)) } }

    // MARK: Steps

    /// One at a time: a new one starts when the one before has really ended.
    private func measure() async -> NetReport {
        let old = measuring
        old?.cancel()
        let new = Task { [inspector] in
            _ = await old?.value
            return Task.isCancelled ? NetReport(uses: [], isReliable: false, hasVPN: false) : await inspector.look()
        }
        measuring = new
        return await new.value
    }
    private func show(_ report: NetReport, note: String? = nil, picked: NetUse? = nil) { state = .shown(report, picked, note: note); age(report) }
    /// The card can stay open for a long time.
    private func age(_ report: NetReport) {
        ageing?.cancel()
        guard report.isReliable, !report.isOld else { return }
        ageing = Task { [weak self, staysTrue] in
            guard (try? await Task.sleep(for: staysTrue)) != nil, let self, case .shown(let report, let picked, let note) = self.state else { return }
            self.state = .shown(report.aged, picked, note: note)
        }
    }

    private func verify(_ use: NetUse, _ turn: Int) async {
        guard isCurrent(turn) else { return }
        guard isShown else { return reset() } // nobody is looking any more
        state = .measuring(after: use)
        try? await Task.sleep(for: recheck)
        guard isCurrent(turn) else { return }
        let now = await measure(), name = use.blocker?.displayName ?? ""
        guard isCurrent(turn) else { return }
        if let again = now.uses.first(where: { $0.blocker != nil && $0.blocker?.bundlePath == use.blocker?.bundlePath && $0.blocker?.displayName == name }) {
            show(now, note: Sentences.netAgain(name), picked: again)
        } else { state = .released(name, now) }
    }
    private func explain(_ error: any Error, _ report: NetReport, _ use: NetUse, _ turn: Int) {
        guard isCurrent(turn) else { return }
        if case ProcessActionError.changed = error { return check() }
        state = .shown(report.aged, use, note: Sentences.couldNotAsk)
    }

    private func isCurrent(_ turn: Int) -> Bool { turn == self.turn }
    private func become(_ new: NetState) { task?.cancel(); measuring?.cancel(); ageing?.cancel(); turn += 1; state = new }
    private func run(_ first: NetState, _ work: @escaping @MainActor (NetModel, Int) async -> Void) {
        become(first)
        let turn = turn
        task = Task { [weak self] in if let self { await work(self, turn) } }
    }
}
