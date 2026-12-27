import Foundation
import Combine

public enum FocusState: Sendable {
    case idle
    case shown(FocusJump, note: String?)
    case waiting(FocusJump, stage: WaitStage)
    /// It really closed.
    case closed(String)

    public var isIdle: Bool { if case .idle = self { true } else { false } }
    public var isClosed: Bool { if case .closed = self { true } else { false } }
    public var waitStage: WaitStage? { if case .waiting(_, let stage) = self { stage } else { nil } }
    public var mood: Mood {
        switch self {
        case .idle: .idle
        case .shown(_, let note): note == nil ? .found : .sorry
        case .waiting: .working
        case .closed: .popped
        }
    }
}

/// Remembers which apps came to the front by themselves in the last hour, and lists the ones that still matter. Only in memory, and gone when Wholdit quits.
@MainActor public final class FocusModel: ObservableObject {
    @Published public internal(set) var state: FocusState = .idle
    /// Latest first.
    @Published public internal(set) var jumps: [FocusJump] = []

    private struct Seen { let key: String; var blocker: Blocker; var dates: [Date]; var whileTyping: Bool }
    private static let window: TimeInterval = 3600
    /// How long a jump stays on the list. It is counted for the whole hour anyway, in case the app does it again.
    private static let onceStays: TimeInterval = 600, closedStays: TimeInterval = 120

    private let input: any InputReading
    private let processes: any ProcessInspecting
    private let builder: BlockerBuilder
    private let quitter: any ProcessQuitting
    private let ownPID: pid_t
    /// 1 in the app. Tests don't want to wait.
    private let pace: Double
    private let now: @Sendable () -> Date
    private var seen: [Seen] = []
    private var watcher: FrontWatcher?
    private var front: pid_t?
    private var frontWasLockScreen = false
    private var spaceChange: Date?
    /// The last app that jumped, and the one it pushed away.
    private var last: (thief: pid_t, victim: pid_t?, at: Date)?
    private var turn = 0
    private var task: Task<Void, Never>?

    public convenience init() {
        self.init(input: SystemInput(), processes: SystemProcesses(), resolver: ProcessResolver(), quitter: ProcessActions(), ownPID: ProcessInfo.processInfo.processIdentifier)
    }
    init(input: any InputReading, processes: any ProcessInspecting, resolver: ProcessResolver, quitter: any ProcessQuitting, ownPID: pid_t, pace: Double = 1, now: @escaping @Sendable () -> Date = { Date() }) {
        self.input = input; self.processes = processes; builder = BlockerBuilder(resolver: resolver); self.quitter = quitter; self.ownPID = ownPID; self.pace = pace; self.now = now
    }

    /// Only listens. Nothing runs until an app comes to the front.
    public func start() {
        front = FrontWatcher.front
        watcher = FrontWatcher { [weak self] news in
            switch news {
            case .front(let pid): self?.cameForward(pid)
            case .space: self?.spaceChange = self?.now()
            }
        }
    }

    // MARK: What happened

    @discardableResult func cameForward(_ pid: pid_t) -> Task<Void, Never>? {
        let victim = front, afterLockScreen = frontWasLockScreen, at = now(), start = input.now()
        front = pid
        guard let snapshot = processes.snapshot(of: pid) else { frontWasLockScreen = false; return nil }
        frontWasLockScreen = FocusRules.isLockScreen(snapshot.identity.executablePath)
        guard pid != ownPID, pid != victim, !frontWasLockScreen, !afterLockScreen else { return nil }
        // Asked right away, because some of them are gone a moment later.
        guard let blocker = builder.blockers(from: [OpenFileProcess(pid: pid, command: "", user: "", files: [])]).first else { return nil }
        let age = at.timeIntervalSince1970 - TimeInterval(snapshot.identity.startSeconds)
        return Task { [weak self, input, pace] in
            try? await Task.sleep(for: .seconds(FocusRules.settle * pace))
            let early = input.now()
            try? await Task.sleep(for: .seconds(FocusRules.typing * pace))
            self?.judge(blocker, pid, victim: victim, at: at, start: start, early: early, late: input.now(), appAge: age)
        }
    }

    private func judge(_ blocker: Blocker, _ pid: pid_t, victim: pid_t?, at: Date, start: InputTimes, early: InputTimes, late: InputTimes, appAge: TimeInterval) {
        guard now().timeIntervalSince(at) < 5 else { return } // the Mac slept in between, so the times mean nothing
        // When an app closes, macOS brings the next one forward.
        if let victim, processes.snapshot(of: victim) == nil { return }
        // The app that jumped has stepped back within a minute, and the one before it returns.
        if let last, last.thief == victim, last.victim == pid, at.timeIntervalSince(last.at) < 60 { return self.last = nil }
        let changed = spaceChange.map { abs($0.timeIntervalSince(at)) < 2 } ?? false
        guard let verdict = FocusRules.verdict(start: start, early: early, late: late, appAge: appAge, spaceChanged: changed) else { return }
        last = (pid, victim, at)
        let key = blocker.bundlePath ?? blocker.displayName, before = seen.firstIndex { $0.key == key }.map { seen.remove(at: $0) }
        seen.insert(Seen(key: key, blocker: blocker, dates: (before?.dates ?? []) + [at], whileTyping: verdict == .whileTyping), at: 0)
        updateAges()
    }

    public func updateAges() {
        let now = now()
        seen = seen.compactMap { entry in
            var entry = entry
            entry.dates = Array(entry.dates.filter { now.timeIntervalSince($0) < Self.window }.suffix(100))
            return entry.dates.isEmpty ? nil : entry
        }
        jumps = seen.compactMap { entry in
            let isRunning = entry.blocker.processes.contains { processes.snapshot(of: $0.pid)?.identity.startSeconds == $0.startSeconds }
            let age = max(0, now.timeIntervalSince(entry.dates.last ?? now))
            guard age < (!isRunning ? Self.closedStays : entry.dates.count == 1 ? Self.onceStays : Self.window) else { return nil }
            return FocusJump(blocker: entry.blocker, count: entry.dates.count, age: age, whileTyping: entry.whileTyping, hasClosed: !isRunning)
        }
    }

    // MARK: What the user can do

    public func open(_ jump: FocusJump) { become(.shown(jump, note: nil)) }

    public func quit() {
        guard case .shown(let jump, _) = state, let target = jump.quitTarget else { return }
        run(.waiting(jump, stage: .asked)) { model, turn in
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, jump, turn) }
            let exited = await model.quitter.waitThroughStages(target) { stage in
                guard model.isCurrent(turn) else { return false }
                if model.state.waitStage != stage { model.state = .waiting(jump, stage: stage) }
                return true
            }
            if exited { model.finish(jump, turn) }
        }
    }

    /// Only after a polite request has been left unanswered, and only when the user confirmed it.
    public func forceQuit(userConfirmed: Bool) {
        guard userConfirmed, case .waiting(let jump, .canForce) = state, let target = jump.blocker.quitTarget else { return }
        run(.waiting(jump, stage: .asked)) { model, turn in
            do { try await model.quitter.forceQuit(target, userConfirmed: userConfirmed) } catch ProcessActionError.alreadyGone {} catch { return model.explain(error, jump, turn) }
            if await model.quitter.waitForExit(target, timeout: .seconds(5)) { model.finish(jump, turn) } else if model.isCurrent(turn) { model.state = .waiting(jump, stage: .canForce) }
        }
    }

    public func stopWaiting() { if case .waiting(let jump, _) = state { become(.shown(jump, note: nil)) } }
    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }
    public func reset() { become(.idle); updateAges() }

    // MARK: Steps

    private func finish(_ jump: FocusJump, _ turn: Int) {
        guard isCurrent(turn) else { return }
        seen.removeAll { $0.key == jump.blocker.bundlePath ?? jump.blocker.displayName }
        updateAges()
        state = .closed(jump.blocker.displayName)
    }
    private func explain(_ error: any Error, _ jump: FocusJump, _ turn: Int) {
        guard isCurrent(turn) else { return }
        state = .shown(jump, note: Sentences.couldNotAsk)
    }
    private func isCurrent(_ turn: Int) -> Bool { turn == self.turn }
    private func become(_ new: FocusState) { task?.cancel(); turn += 1; state = new }
    private func run(_ new: FocusState, _ work: @escaping @MainActor (FocusModel, Int) async -> Void) {
        become(new)
        let turn = turn
        task = Task { [weak self] in if let self { await work(self, turn) } }
    }
}
