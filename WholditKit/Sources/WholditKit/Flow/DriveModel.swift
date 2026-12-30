import Foundation
import Combine

/// What the drive screen shows, and the only code that moves it from one state to the next.
@MainActor public final class DriveModel: ObservableObject {
    @Published public internal(set) var state: DriveState = .idle
    @Published public internal(set) var drives: [Volume] = []
    /// Drives that eject together, by volume.
    @Published public internal(set) var companions: [Volume.ID: [String]] = [:]

    private let disks: any VolumeHandling
    private let scanner: any OpenFileScanning
    private let builder: BlockerBuilder
    private let quitter: any ProcessQuitting
    private let retryPause: Span
    /// How long an eject gets before we look at how it went. macOS answers within half a second.
    private let settle: Span
    /// macOS's own message tries again every 2.2 seconds. After this long without a try it has stopped.
    private let retryGap: Span
    /// Called when an eject that was started somewhere else has failed, and there is something to show.
    public var onNoticed: (@MainActor () -> Void)?
    private var attempts: EjectAttempts
    /// Disks that Wholdit is ejecting itself, or was a moment ago.
    private var ours: [String: Moment] = [:]
    /// Disks with an eject of ours that has no answer yet.
    private var ejecting: [String: Int] = [:]
    /// Volumes that macOS let go of properly, as opposed to being pulled out.
    private var released: Set<Volume.ID> = []
    /// Every action gets a new number. A result with an old number is dropped.
    private var turn = 0
    private var task: Task<Void, Never>?

    public convenience init() {
        self.init(disks: VolumeActions(), scanner: LsofScanner(), resolver: ProcessResolver(), quitter: ProcessActions(), retryPause: .milliseconds(500))
    }
    init(disks: any VolumeHandling, scanner: any OpenFileScanning, resolver: ProcessResolver, quitter: any ProcessQuitting, retryPause: Span,
         settle: Span = .seconds(1), quiet: Span = .seconds(4), retryGap: Span = .seconds(3)) {
        self.disks = disks; self.scanner = scanner; self.builder = BlockerBuilder(resolver: resolver); self.quitter = quitter; self.retryPause = retryPause
        self.settle = settle; self.retryGap = retryGap; attempts = EjectAttempts(quiet: quiet)
    }

    public func refresh() {
        let all = disks.mounted()
        released.subtract(all.map(\.id))
        drives = all.filter { VolumeRules.mayEject($0, among: all) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        companions = Dictionary(uniqueKeysWithValues: drives.map { ($0.id, others(than: $0, among: all)) })
    }

    // MARK: What the user can do

    /// `false` when it isn't a drive.
    /// `asksFirst` is for places where people don't expect an eject right away.
    @discardableResult public func drop(_ urls: [URL], asksFirst: Bool = false) -> Bool {
        let all = disks.mounted()
        guard let url = urls.first, let volume = all.first(where: { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }) else { return false }
        guard VolumeRules.mayEject(volume, among: all) else { become(.failed(Sentences.notEjectable(volume))); return true }
        let others = others(than: volume, among: all)
        if others.isEmpty, !asksFirst { eject(volume) } else { become(.confirming(volume, others: others)) }
        return true
    }

    public func eject(_ volume: Volume) {
        run(.inspecting(volume)) { model, turn in await model.tryEject(volume, tries: 1, turn) }
    }

    public func retry() { if let volume = state.problem?.volume { eject(volume) } }

    public func quit(_ blocker: Blocker) {
        guard case .blocked(let problem) = state, let target = blocker.quitTarget else { return }
        run(.waiting(problem, for: blocker, stage: .asked)) { model, turn in
            do { try await model.quitter.askToQuit(target) } catch ProcessActionError.alreadyGone {} catch {
                return await model.explain(error, problem, turn)
            }
            let exited = await model.quitter.waitThroughStages(target) { stage in
                guard model.isCurrent(turn) else { return false }
                if model.state.waitStage != stage { model.state = .waiting(problem, for: blocker, stage: stage) }
                return true
            }
            guard exited else { return }
            await model.tryEject(problem.volume, tries: 6, turn)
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
            await model.tryEject(problem.volume, tries: 6, turn)
        }
    }

    /// The app was already asked to quit, so it may still do so.
    public func stopWaiting() { if case .waiting(let problem, _, _) = state { become(.blocked(problem)) } }

    public func show(_ id: ProcessIdentity) { Task { [quitter] in _ = await quitter.show(id) } }

    public func reset() { become(.idle); refresh() }

    // MARK: Ejects started somewhere else

    public func noticed(_ news: EjectNews) {
        switch news {
        case .asked(let path):
            released.remove(path)
            let all = disks.mounted()
            guard let volume = all.first(where: { $0.id == path }), VolumeRules.mayEject(volume, among: all) else { return }
            let isOurs = ours[volume.diskKey].map { $0 > .now } ?? false
            attempts.add(volume, isOurs: isOurs)
            if isOurs { return attempts.setTold(volume) }
            guard attempts.startLooking(volume) else { return }
            Task { [weak self, settle] in
                try? await Task.sleep(for: settle)
                await self?.look(at: volume)
            }
        case .released(let path):
            released.insert(path)
            // During our own eject the disk itself comes last, and that can still fail. Its answer decides.
            if let problem = state.problem, ejecting[problem.volume.diskKey] == nil { finishIfOut(problem) }
        }
    }
    private func finishIfOut(_ problem: DriveProblem) {
        if isOut(problem.volume) { become(.done([problem.volume.name] + problem.others)); refresh() }
    }

    /// Only looks. The eject belongs to whoever asked for it.
    private func look(at volume: Volume) async {
        defer { attempts.stopLooking(volume) }
        guard mayInterrupt, isStillIn(volume) else { return }
        let problem = await diagnose(volume, refusedBy: nil, stuck: nil, note: nil)
        guard mayInterrupt, isStillIn(volume), !attempts.wasTold(volume) else { return }
        // With nobody to name, wait for a second try. It proves that the first one failed and isn't just slow.
        guard !problem.blockers.isEmpty || attempts.wasRepeated(volume) else { return }
        attempts.setTold(volume)
        become(.blocked(problem))
        onNoticed?()
    }

    private var mayInterrupt: Bool { !state.isBusy && state.waitStage == nil }
    private func isStillIn(_ volume: Volume) -> Bool { disks.mounted().contains { $0.id == volume.id && $0.disk == volume.disk } }
    /// macOS let go of this volume, and nothing else on its disk is in use.
    private func isOut(_ volume: Volume) -> Bool {
        released.contains(volume.id) && !disks.mounted().contains { $0.diskKey == volume.diskKey }
    }

    // MARK: Steps

    private func tryEject(_ volume: Volume, tries: Int, _ turn: Int) async {
        let all = disks.mounted()
        let names = [volume.name] + others(than: volume, among: all)
        await letMacOSFinish(volume, rounds: tries > 1 ? 2 : 1, turn)
        for attempt in 1...tries {
            guard isCurrent(turn) else { return }
            ours[volume.diskKey] = .now + .seconds(3600)
            ejecting[volume.diskKey, default: 0] += 1
            let result = await disks.eject(volume)
            ejecting[volume.diskKey] = ejecting[volume.diskKey].flatMap { $0 > 1 ? $0 - 1 : nil }
            ours[volume.diskKey] = .now + .milliseconds(500) // the news about it can arrive a little later
            guard isCurrent(turn) else {
                // Nobody waits for this any more, but the card may still say that the drive is stuck.
                if result == .ejected, let problem = state.problem, problem.volume.diskKey == volume.diskKey { finishIfOut(problem) }
                return
            }
            switch result {
            case .ejected: state = .done(names); return refresh()
            case .blocked(let pid, let stuck):
                // Right after an app quits, macOS can need a moment.
                if attempt < tries { try? await Task.sleep(for: retryPause); continue }
                await findBlockers(volume, refusedBy: pid, stuck: stuck, note: nil, turn)
            case .vanished:
                // Finder keeps trying too, and may have been faster. The news about that can take a moment.
                for _ in 0..<20 where !isOut(volume) { try? await Task.sleep(for: .milliseconds(50)) }
                guard isCurrent(turn) else { return }
                state = isOut(volume) ? .done(names) : .failed(released.contains(volume.id) ? Sentences.othersStillIn(volume.name) : Sentences.vanished(volume.name))
                refresh()
            case .refused: state = .failed(Sentences.notEjectable(volume))
            case .stillHeld(let pid):
                let holder = pid.flatMap { builder.blockers(from: [OpenFileProcess(pid: $0, command: "", user: "", files: [])]).first }
                state = .failed(Sentences.stillHeld(volume.name, by: holder?.displayName))
                refresh()
            case .noAnswer: state = .failed(Sentences.noAnswer(volume.name))
            case .failed(let why): state = .failed(Sentences.ejectFailed(volume.name, why))
            }
            return
        }
    }

    /// While macOS shows its own "wasn't ejected" message, that message keeps trying. If we eject first, it goes on trying
    /// forever with a drive that is gone. So it gets its turn, and we only step in when it doesn't work or has stopped.
    private func letMacOSFinish(_ volume: Volume, rounds: Int, _ turn: Int) async {
        guard let before = attempts.retries(volume, within: retryGap) else { return }
        while isCurrent(turn), isStillIn(volume), let now = attempts.retries(volume, within: retryGap), now <= before + rounds {
            // The last round needs a moment to show its result.
            if now == before + rounds { try? await Task.sleep(for: min(settle, .milliseconds(500))); return }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    private func findBlockers(_ volume: Volume, refusedBy pid: pid_t?, stuck: URL?, note: String?, _ turn: Int) async {
        let problem = await diagnose(volume, refusedBy: pid, stuck: stuck, note: note)
        if isCurrent(turn) { state = .blocked(problem) }
    }

    private func diagnose(_ volume: Volume, refusedBy pid: pid_t?, stuck: URL?, note: String?) async -> DriveProblem {
        let all = disks.mounted(), affected = VolumeRules.sharing(volume, among: all)
        let scan = await scanner.volumes(affected.map(\.url))
        var rows = scan.processes
        // The refusal names one process, and it can be one that lsof isn't allowed to see.
        if let pid, pid > 0, !rows.contains(where: { $0.pid == pid }) { rows.append(OpenFileProcess(pid: pid, command: "", user: "", files: [])) }
        let blockers = builder.blockers(from: rows)
        let completeness: Completeness = blockers.isEmpty ? .blockedButUnknown : scan.status.completeness
        // macOS says which volume is stuck. Without that, it's the one with the open files.
        let files = rows.flatMap(\.files).map(\.name)
        let stuckVolume = affected.first { $0.url.path == stuck?.path }
            ?? affected.first { v in stuck == nil && files.contains { $0 == v.id || $0.hasPrefix(v.id + "/") } }
        return DriveProblem(volume: volume, stuckName: stuckVolume?.name ?? volume.name, blockers: blockers, completeness: completeness, note: note,
                            others: others(than: volume, among: all))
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
