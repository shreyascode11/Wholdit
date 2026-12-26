import Foundation
import Observation

/// What the drive screen shows, and the only code that moves it from one state to the next.
@MainActor @Observable public final class DriveModel {
    public internal(set) var state: DriveState = .idle
    public internal(set) var drives: [Volume] = []
    /// Drives that eject together, by volume.
    public internal(set) var companions: [Volume.ID: [String]] = [:]

    private let disks: any VolumeHandling
    private let scanner: any OpenFileScanning
    private let builder: BlockerBuilder
    private let quitter: any ProcessQuitting
    private let retryPause: Duration
    /// Every action gets a new number. A result with an old number is dropped.
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var task: Task<Void, Never>?

    public convenience init() {
        self.init(disks: VolumeActions(), scanner: LsofScanner(), resolver: ProcessResolver(), quitter: ProcessActions(), retryPause: .milliseconds(500))
    }
    init(disks: any VolumeHandling, scanner: any OpenFileScanning, resolver: ProcessResolver, quitter: any ProcessQuitting, retryPause: Duration) {
        self.disks = disks; self.scanner = scanner; self.builder = BlockerBuilder(resolver: resolver); self.quitter = quitter; self.retryPause = retryPause
    }

    public func refresh() {
        let all = disks.mounted()
        drives = all.filter { VolumeRules.mayEject($0, among: all) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        companions = Dictionary(uniqueKeysWithValues: drives.map { ($0.id, others(than: $0, among: all)) })
    }

    // MARK: What the user can do

    public func drop(_ urls: [URL]) {
        let all = disks.mounted()
        guard let url = urls.first else { return }
        guard let volume = all.first(where: { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }) else { return become(.failed(Sentences.onlyDrivesYet)) }
        guard VolumeRules.mayEject(volume, among: all) else { return become(.failed(Sentences.notEjectable(volume.name))) }
        let others = others(than: volume, among: all)
        if others.isEmpty { eject(volume) } else { become(.confirming(volume, others: others)) }
    }

    public func eject(_ volume: Volume) {
        run(.inspecting(volume)) { model, turn in await model.tryEject(volume, attempts: 1, turn) }
    }

    public func retry() { if let volume = state.problem?.volume { eject(volume) } }

    public func quit(_ blocker: Blocker) {
        guard case .blocked(let problem) = state, let target = blocker.quitTarget else { return }
        run(.waiting(problem, for: blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch {
                return await model.explain(error, problem, turn)
            }
            // Together these are the ten seconds that `ProcessActions` wants before a force quit.
            var exited = await model.quitter.waitForExit(target, timeout: .seconds(3))
            for (stage, wait) in [(DriveState.WaitStage.mayBeSaving, Duration.seconds(8)), (.canForce, .seconds(5))] where !exited {
                guard model.isCurrent(turn) else { return }
                model.state = .waiting(problem, for: blocker, stage: stage)
                exited = await model.quitter.waitForExit(target, timeout: wait)
            }
            while !exited, model.isCurrent(turn) { exited = await model.quitter.waitForExit(target, timeout: .seconds(5)) }
            await model.tryEject(problem.volume, attempts: 6, turn)
        }
    }

    /// Only after a polite request has been left unanswered, and only when the user confirmed it.
    public func forceQuit(_ blocker: Blocker, userConfirmed: Bool) {
        guard userConfirmed, case .waiting(let problem, let waitingFor, .canForce) = state, waitingFor.id == blocker.id, let target = blocker.quitTarget else { return }
        run(.waiting(problem, for: blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.forceQuit(target, userConfirmed: userConfirmed) } catch ProcessActionError.alreadyGone {} catch {
                return await model.explain(error, problem, turn)
            }
            _ = await model.quitter.waitForExit(target, timeout: .seconds(5))
            await model.tryEject(problem.volume, attempts: 6, turn)
        }
    }

    /// The app was already asked to quit, so it may still do so.
    public func stopWaiting() { if case .waiting(let problem, _, _) = state { become(.blocked(problem)) } }

    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }

    public func reset() { become(.idle); refresh() }

    // MARK: Steps

    private func tryEject(_ volume: Volume, attempts: Int, _ turn: Int) async {
        let all = disks.mounted()
        let names = [volume.name] + others(than: volume, among: all)
        for attempt in 1...attempts {
            guard isCurrent(turn) else { return }
            let result = await disks.eject(volume)
            guard isCurrent(turn) else { return }
            switch result {
            case .ejected: state = .done(names); return refresh()
            case .blocked(let pid, let stuck):
                // Right after an app quits, macOS can need a moment.
                if attempt < attempts { try? await Task.sleep(for: retryPause); continue }
                await findBlockers(volume, refusedBy: pid, stuck: stuck, note: nil, turn)
            case .vanished: state = .failed(Sentences.vanished(volume.name)); refresh()
            case .refused: state = .failed(Sentences.notEjectable(volume.name))
            case .noAnswer: state = .failed(Sentences.noAnswer(volume.name))
            case .failed(let why): state = .failed(Sentences.ejectFailed(volume.name, why))
            }
            return
        }
    }

    private func findBlockers(_ volume: Volume, refusedBy pid: pid_t?, stuck: URL?, note: String?, _ turn: Int) async {
        let affected = VolumeRules.sharing(volume, among: disks.mounted())
        let scan = await scanner.volumes(affected.map(\.url))
        guard isCurrent(turn) else { return }
        var rows = scan.processes
        // The refusal names one process, and it can be one that lsof isn't allowed to see.
        if let pid, pid > 0, !rows.contains(where: { $0.pid == pid }) { rows.append(OpenFileProcess(pid: pid, command: "", user: "", files: [])) }
        let blockers = builder.blockers(from: rows)
        let completeness: Completeness = blockers.isEmpty ? .blockedButUnknown : OpenFileInspector.completeness(scan.status)
        let stuckName = affected.first { $0.url.path == stuck?.path }?.name ?? volume.name
        state = .blocked(DriveProblem(volume: volume, stuckName: stuckName, blockers: blockers, completeness: completeness, note: note))
    }

    private func explain(_ error: any Error, _ problem: DriveProblem, _ turn: Int) async {
        guard isCurrent(turn) else { return }
        if case ProcessActionError.changed = error {
            return await findBlockers(problem.volume, refusedBy: nil, stuck: nil, note: Sentences.changedWhileLooking, turn)
        }
        var problem = problem
        problem.note = Sentences.couldNotAsk
        state = .blocked(problem)
    }

    // MARK: Turns

    private func others(than volume: Volume, among all: [Volume]) -> [String] {
        VolumeRules.sharing(volume, among: all).dropFirst().filter(\.isVisible).map(\.name)
    }
    private func isCurrent(_ turn: Int) -> Bool { turn == self.turn }
    private func become(_ new: DriveState) { task?.cancel(); turn += 1; state = new }
    private func run(_ first: DriveState, _ work: @escaping @MainActor (DriveModel, Int) async -> Void) {
        become(first)
        let turn = turn
        task = Task { [weak self] in if let self { await work(self, turn) } }
    }
}
