import Foundation
import Observation

public struct FileProblem: Sendable {
    public let url: URL
    public let findings: [Finding]
    public let completeness: Completeness
    /// Something to say first, such as why the last step didn't work.
    public var note: String?

    /// The first fix, but only when nothing stands in the way that can't be fixed. Otherwise pressing it wouldn't help.
    /// Something that merely has the file open doesn't stand in the way of the other fixes.
    public var mainFix: Int? {
        func canFix(_ f: Finding) -> Bool { if case .explainOnly = f.remedy { false } else { true } }
        return findings.contains { !canFix($0) && $0.blocker == nil } ? nil : findings.firstIndex(where: canFix)
    }
    /// Looking again can't change this answer.
    public var isPermanent: Bool {
        findings.contains { switch $0.reason { case .protectedBySystem, .readOnlyVolume: true; default: false } }
    }
    /// Nothing is left to try here, so the main button is "Done".
    public var isFinal: Bool {
        completeness == .complete && findings.allSatisfy { if case .explainOnly = $0.remedy { $0.blocker == nil } else { false } }
    }
}

public enum FileState: Sendable {
    case idle
    /// `checked` is set once a folder takes a while.
    case inspecting(URL, checked: Int?)
    case found(FileProblem)
    case confirmingUnlock(FileProblem, [FileID])
    case waiting(FileProblem, for: Blocker, stage: WaitStage)
    /// Nothing found on the first look.
    case clear(URL)
    /// Nothing left after a fix.
    case free(URL)

    public var isIdle: Bool { if case .idle = self { true } else { false } }
    public var isBusy: Bool { if case .inspecting = self { true } else { false } }
    public var waitStage: WaitStage? { if case .waiting(_, _, let stage) = self { stage } else { nil } }
    public var problem: FileProblem? {
        switch self {
        case .found(let p), .confirmingUnlock(let p, _), .waiting(let p, _, _): p
        default: nil
        }
    }
}

/// What the file screens show, and the only code that moves between them.
@MainActor @Observable public final class FileModel {
    public internal(set) var state: FileState = .idle

    private let inspector: FileInspector
    private let quitter: any ProcessQuitting
    private let unlocker: any FileUnlocking
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var task: Task<Void, Never>?

    public convenience init() { self.init(inspector: FileInspector(), quitter: ProcessActions(), unlocker: FileActions()) }
    init(inspector: FileInspector, quitter: any ProcessQuitting, unlocker: any FileUnlocking) {
        self.inspector = inspector; self.quitter = quitter; self.unlocker = unlocker
    }

    // MARK: What the user can do

    public func check(_ urls: [URL]) {
        guard let url = urls.first else { return }
        look(at: url, note: urls.count > 1 ? Sentences.oneAtATime : nil, afterFix: false)
    }

    public func checkTrash() { look(at: Trash.folder, note: nil, afterFix: false) }
    public func checkAgain() { if let url = state.problem?.url { look(at: url, note: nil, afterFix: false) } }

    /// Asks first when it is more than one item.
    public func unlock(_ items: [FileID]) {
        guard case .found(let problem) = state else { return }
        if items.count > 1 { become(.confirmingUnlock(problem, items)) } else { change(problem, items, userConfirmed: false) }
    }
    public func confirmUnlock() { if case .confirmingUnlock(let problem, let items) = state { change(problem, items, userConfirmed: true) } }
    public func cancelUnlock() { if case .confirmingUnlock(let problem, _) = state { become(.found(problem)) } }

    public func quit(_ blocker: Blocker) {
        guard case .found(let problem) = state, let target = blocker.quitTarget else { return }
        run(.waiting(problem, for: blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, problem, turn) }
            let exited = await model.quitter.waitThroughStages(target) { stage in
                guard model.isCurrent(turn) else { return false }
                if model.state.waitStage != stage { model.state = .waiting(problem, for: blocker, stage: stage) }
                return true
            }
            if exited, model.isCurrent(turn) { model.look(at: problem.url, note: nil, afterFix: true) }
        }
    }

    /// Only after a polite request has been left unanswered, and only when the user confirmed it.
    public func forceQuit(_ blocker: Blocker, userConfirmed: Bool) {
        guard userConfirmed, case .waiting(let problem, let waitingFor, .canForce) = state, waitingFor.id == blocker.id, let target = blocker.quitTarget else { return }
        run(.waiting(problem, for: blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.forceQuit(target, userConfirmed: userConfirmed) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, problem, turn) }
            let exited = await model.quitter.waitForExit(target, timeout: .seconds(5))
            if model.isCurrent(turn) { model.look(at: problem.url, note: nil, afterFix: exited) }
        }
    }

    public func stopWaiting() { if case .waiting(let problem, _, _) = state { become(.found(problem)) } }
    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }
    /// Also stops a folder that is still being checked.
    public func reset() { become(.idle) }

    // MARK: Steps

    private func look(at url: URL, note: String?, afterFix: Bool) {
        run(.inspecting(url, checked: nil)) { model, turn in
            let diagnosis = Trash.isTrash(url) ? await model.inspector.inspectTrash() : await model.inspector.inspect(url) { [weak model] count in
                Task { @MainActor in
                    guard let model, model.isCurrent(turn), model.state.isBusy else { return }
                    model.state = .inspecting(url, checked: count)
                }
            }
            guard model.isCurrent(turn) else { return }
            if diagnosis.findings.isEmpty, diagnosis.completeness == .complete, note == nil { model.state = afterFix ? .free(url) : .clear(url) } else {
                model.state = .found(FileProblem(url: url, findings: diagnosis.findings, completeness: diagnosis.completeness, note: note))
            }
        }
    }

    private func change(_ problem: FileProblem, _ items: [FileID], userConfirmed: Bool) {
        run(.inspecting(problem.url, checked: nil)) { model, turn in
            let result = try? await model.unlocker.unlock(items, userConfirmed: userConfirmed)
            guard model.isCurrent(turn) else { return }
            let note: String? = switch result {
            case nil: Sentences.couldNotUnlock(items.count)
            case let r? where r.refused > 0: Sentences.couldNotUnlock(r.refused)
            case let r? where r.changed > 0: Sentences.changedWhileLooking
            default: nil
            }
            model.look(at: problem.url, note: note, afterFix: true)
        }
    }

    private func explain(_ error: any Error, _ problem: FileProblem, _ turn: Int) {
        guard isCurrent(turn) else { return }
        if case ProcessActionError.changed = error { return look(at: problem.url, note: Sentences.changedWhileLooking, afterFix: false) }
        var problem = problem
        problem.note = Sentences.couldNotAsk
        state = .found(problem)
    }

    private func isCurrent(_ turn: Int) -> Bool { turn == self.turn }
    private func become(_ new: FileState) { task?.cancel(); turn += 1; state = new }
    private func run(_ first: FileState, _ work: @escaping @MainActor (FileModel, Int) async -> Void) {
        become(first)
        let turn = turn
        task = Task { [weak self] in if let self { await work(self, turn) } }
    }
}
