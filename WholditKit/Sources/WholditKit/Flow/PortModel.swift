import Foundation
import Observation

public enum PortState: Sendable {
    case idle
    case checking(UInt16)
    case held(PortReport)
    case waiting(PortReport, for: PortHolder, stage: WaitStage)
    /// A trial reservation of the port worked.
    case free(UInt16)
    /// Nobody listens any more, but the port isn't provably free yet.
    case clearing(UInt16)

    public var isIdle: Bool { if case .idle = self { true } else { false } }
    public var isFree: Bool { if case .free = self { true } else { false } }
    public var waitStage: WaitStage? { if case .waiting(_, _, let stage) = self { stage } else { nil } }
    public var report: PortReport? {
        switch self {
        case .held(let r), .waiting(let r, _, _): r
        default: nil
        }
    }
}

/// What the port screens show, and the only code that moves between them.
@MainActor @Observable public final class PortModel {
    public internal(set) var state: PortState = .idle
    public internal(set) var list: PortList?
    /// Why the typed port was not accepted.
    public internal(set) var typedError: String?
    /// Whether Wholdit closed something since this port was first looked at.
    public internal(set) var hasClosedSomething = false

    private let inspector: PortInspector
    private let quitter: any ProcessQuitting
    /// Looks more than once after freeing a port, because a server can take a moment to come back.
    private let rechecks: [Duration]
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var listing: Task<Void, Never>?

    public convenience init() { self.init(inspector: PortInspector(), quitter: ProcessActions(), rechecks: [.milliseconds(500), .milliseconds(1500)]) }
    init(inspector: PortInspector, quitter: any ProcessQuitting, rechecks: [Duration]) {
        self.inspector = inspector; self.quitter = quitter; self.rechecks = rechecks
    }

    public func refresh() {
        listing?.cancel()
        listing = Task { [weak self, inspector] in
            let list = await inspector.list()
            if !Task.isCancelled { self?.list = list }
        }
    }

    // MARK: What the user can do

    /// `false` when it isn't a port number.
    @discardableResult public func check(typed text: String) -> Bool {
        var digits = text.trimmingCharacters(in: .whitespaces)[...]
        if digits.first == ":" { digits = digits.dropFirst() }
        guard digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber), let port = UInt16(digits), port > 0 else {
            typedError = Sentences.notAPort
            return false
        }
        typedError = nil
        check(port)
        return true
    }
    public func clearTypedError() { typedError = nil }

    public func check(_ port: UInt16) { hasClosedSomething = false; look(at: port, note: nil) }

    public func quit(_ holder: PortHolder) {
        guard case .held(let report) = state, holder.advice == .quit, let target = holder.blocker.quitTarget else { return }
        run(.waiting(report, for: holder, stage: .asked)) { model, turn in
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, report, turn) }
            let exited = await model.quitter.waitThroughStages(target) { stage in
                guard model.isCurrent(turn) else { return false }
                if model.state.waitStage != stage { model.state = .waiting(report, for: holder, stage: stage) }
                return true
            }
            if exited { await model.verify(report, closed: holder, turn) }
        }
    }

    /// Only after a polite request has been left unanswered, and only when the user confirmed it.
    public func forceQuit(_ holder: PortHolder, userConfirmed: Bool) {
        guard userConfirmed, case .waiting(let report, let waitingFor, .canForce) = state, waitingFor.id == holder.id, let target = holder.blocker.quitTarget else { return }
        run(.waiting(report, for: holder, stage: .asked)) { model, turn in
            do { try await model.quitter.forceQuit(target, userConfirmed: userConfirmed) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, report, turn) }
            _ = await model.quitter.waitForExit(target, timeout: .seconds(5))
            await model.verify(report, closed: holder, turn)
        }
    }

    public func stopWaiting() { if case .waiting(let report, _, _) = state { become(.held(report)) } }
    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }
    public func reset() { become(.idle); typedError = nil; refresh() }

    // MARK: Steps

    private func look(at port: UInt16, note: String?) {
        run(.checking(port)) { model, turn in
            let report = await model.inspector.check(port)
            guard model.isCurrent(turn) else { return }
            model.settle(report, note: note)
        }
    }

    private func settle(_ report: PortReport, note: String?) {
        var report = report
        report.note = note
        state = switch report.availability {
        case .free: .free(report.port)
        case .unsure: .clearing(report.port)
        case .taken: .held(report)
        }
    }

    /// Success is claimed only when every check found the port free.
    private func verify(_ before: PortReport, closed: PortHolder, _ turn: Int) async {
        guard isCurrent(turn) else { return }
        let port = before.port, name = closed.blocker.displayName
        hasClosedSomething = true
        state = .checking(port)
        for (i, pause) in rechecks.enumerated() {
            try? await Task.sleep(for: pause)
            guard isCurrent(turn) else { return }
            let report = await inspector.check(port)
            guard isCurrent(turn) else { return }
            let new = report.holders.first { $0.blocker.processes.allSatisfy { !before.pids.contains($0.pid) } }
            if let new {
                let isSame = new.blocker.displayName == name
                return settle(report, note: isSame ? Sentences.restarted(port, by: inspector.starter(of: new)) : Sentences.taken(port, by: new.blocker.displayName))
            }
            if i == rechecks.count - 1 { settle(report, note: report.availability == .taken ? Sentences.stillHeld(port, closed: name) : nil) }
        }
    }

    private func explain(_ error: any Error, _ report: PortReport, _ turn: Int) {
        guard isCurrent(turn) else { return }
        if case ProcessActionError.changed = error { return look(at: report.port, note: Sentences.changedWhileLooking) }
        settle(report, note: Sentences.couldNotAsk)
    }

    private func isCurrent(_ turn: Int) -> Bool { turn == self.turn }
    private func become(_ new: PortState) { task?.cancel(); turn += 1; state = new }
    private func run(_ first: PortState, _ work: @escaping @MainActor (PortModel, Int) async -> Void) {
        become(first)
        let turn = turn
        task = Task { [weak self] in if let self { await work(self, turn) } }
    }
}
