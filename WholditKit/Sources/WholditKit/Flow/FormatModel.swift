import Foundation
import Combine

/// A finished, compared copy of a drive.
public struct SavedCopy: Sendable, Hashable {
    /// As it was before it was erased.
    public let volume: Volume
    public let folder: URL
    public let original: DriveTally
    /// To see whether the copy is still the way we left it.
    let copy: DriveTally
    /// Deleted things on the drive are not part of the copy.
    public let leavesTrash: Bool
}

public enum FormatTrouble: Error, Sendable, Hashable {
    /// Before the copy.
    case notErasable, shares([String]), otherParts, timeMachine, nothingOnIt, unreadable([String])
    case sameDisk, folderReadOnly, noRoom(needed: Int64, free: Int64), tooBigForFolder(DriveFormat)
    /// While copying.
    case driveGone, folderGone, full, incomplete([String]), changedMeanwhile
    /// After it.
    case copyChanged, driveChanged, notEmpty, noRoomOnDrive, tooBigForDrive
}

public enum FormatState: Sendable, Hashable {
    case idle
    case shown(Volume)
    /// Counting the files.
    case measuring(Volume)
    case copying(Volume, CopyProgress, isBack: Bool)
    /// The copy is whole. `wrong` is set when the drive was erased in a format that doesn't fit.
    case saved(SavedCopy, wrong: DriveFormat?)
    /// Making sure that nothing changed, right before the user erases the drive.
    case rechecking(SavedCopy)
    case erased(SavedCopy, Volume)
    case finished(Volume, SavedCopy)
    /// With the copy, if there is one, and the folder of one that wasn't finished.
    case failed(Volume, FormatTrouble, copy: SavedCopy?, unfinished: URL?)

    public var isIdle: Bool { self == .idle }
    public var isBusy: Bool { switch self { case .measuring, .copying, .rechecking: true; default: false } }
}

/// Helps a drive to work on Mac and Windows without losing files: copy everything off, let the user erase it, copy everything back.
/// Wholdit never erases a drive, and never deletes the copy.
@MainActor public final class FormatModel: ObservableObject {
    @Published public internal(set) var state: FormatState = .idle
    /// The job goes on while the user looks at something else.
    @Published public internal(set) var isOpen = false

    private let disks: any VolumeHandling
    private let facts: any DiskFacts
    private let copier = DriveCopier()
    /// Lets a test hold a copy half-way.
    private let whileCopying: @Sendable () -> Void
    private var turn = 0
    private var task: Task<Void, Never>?

    public convenience init() { self.init(disks: VolumeActions(), facts: RealDiskFacts()) }
    init(disks: any VolumeHandling, facts: any DiskFacts, whileCopying: @escaping @Sendable () -> Void = {}) { self.disks = disks; self.facts = facts; self.whileCopying = whileCopying }

    /// There is a copy, or one is being made. It must not be forgotten by accident.
    public var hasJob: Bool {
        switch state { case .idle, .shown, .finished: false; case .failed(_, _, let copy, _): copy != nil; default: true }
    }

    /// Ejecting it now would break the copy.
    public func isUsing(_ volume: Volume) -> Bool {
        switch state { case .measuring(let v), .copying(let v, _, _): v.id == volume.id; case .rechecking(let c): c.volume.id == volume.id; default: false }
    }

    // MARK: What the user can do

    public func open(_ volume: Volume) { if !hasJob { become(.shown(volume)) }; isOpen = true }
    public func open() { isOpen = true }
    /// Goes back to the start screen. A job carries on.
    public func hide() { isOpen = false; if !hasJob { become(.idle) } }
    /// Forgets the job. Whatever was copied stays where it is.
    public func forget() { become(.idle); isOpen = false }

    /// Copies everything on the drive into a new folder in `parent`.
    public func save(in parent: URL) {
        guard case .shown(let volume) = state else { return }
        let all = disks.mounted(), copier = copier, facts = facts, whileCopying = whileCopying
        if let trouble = Self.refusal(volume, all, facts) { return become(.failed(volume, trouble, copy: nil, unfinished: nil)) }
        run(volume, .measuring(volume)) { tell in
            let tally = try copier.measure(volume.url)
            if tally.files == 0 { throw FormatTrouble.nothingOnIt }
            if !tally.unreadable.isEmpty { throw FormatTrouble.unreadable(tally.unreadable) }
            guard let place = facts.place(parent) else { throw FormatTrouble.folderGone }
            if place.disk != nil, place.disk == volume.disk { throw FormatTrouble.sameDisk }
            if place.isReadOnly { throw FormatTrouble.folderReadOnly }
            if let most = place.fit?.biggestFile, tally.biggest > most, let format = place.fit?.format { throw FormatTrouble.tooBigForFolder(format) }
            let needed = Self.room(for: tally)
            if place.free < needed { throw FormatTrouble.noRoom(needed: needed, free: place.free) }

            let folder = try copier.newFolder(named: volume.name, in: parent, unfinished: true)
            do {
                let report = try copier.copy(from: volume.url, to: folder, expecting: tally) { tell(.copying(volume, $0, isBack: false)); whileCopying() }
                if !report.problems.isEmpty { throw FormatTrouble.incomplete(report.problems.map(\.path)) }
                if report.hasChanged { throw FormatTrouble.changedMeanwhile }
                let final = try copier.finish(folder, named: volume.name)
                return .saved(SavedCopy(volume: volume, folder: final, original: tally, copy: try copier.measure(final), leavesTrash: copier.hasTrash(volume.url)), wrong: nil)
            } catch { throw Unfinished(folder: folder, error: error) }
        }
    }

    /// Stops the copy. What was copied so far stays, in a folder that says that it isn't finished.
    public func stop() {
        switch state {
        case .measuring(let volume), .copying(let volume, _, isBack: false): become(.shown(volume))
        case .copying(_, _, isBack: true): if let job { become(.saved(job, wrong: nil)); disksChanged() }
        case .rechecking(let copy): become(.saved(copy, wrong: nil))
        default: break
        }
    }
    private var job: SavedCopy?

    /// Compares the drive and the copy with what was copied. Only then may anyone be sent to erase the drive.
    public func prepareToErase(_ ready: @escaping @MainActor () -> Void) {
        guard case .saved(let saved, let wrong) = state else { return }
        // It has been erased already, only in the wrong format. There is nothing left on it to compare.
        if wrong != nil { return ready() }
        let copier = copier, disks = disks, facts = facts
        run(saved.volume, .rechecking(saved), copy: saved) { _ in
            let all = disks.mounted()
            guard let now = all.first(where: { $0.id == saved.volume.id && $0.device == saved.volume.device && $0.format == saved.volume.format }) else { throw FormatTrouble.driveGone }
            if let trouble = Self.refusal(now, all, facts) { throw trouble }
            guard let copy = try? copier.measure(saved.folder), copy.stamp == saved.copy.stamp else { throw FormatTrouble.copyChanged }
            guard try copier.measure(now.url).stamp == saved.original.stamp else { throw FormatTrouble.driveChanged }
            return .saved(saved, wrong: nil)
        } then: { ready() }
    }

    /// Drives came or went. After the erase, the drive comes back empty.
    public func disksChanged() {
        switch state {
        case .shown(let volume): if !disks.mounted().contains(where: { $0.id == volume.id }) { hide() }
        case .erased(let saved, let volume): if !disks.mounted().contains(where: { $0.id == volume.id && $0.device == volume.device }) { state = .saved(saved, wrong: nil) }
        case .saved(let saved, _):
            let all = disks.mounted(), copier = copier, turn = turn
            Task { [weak self] in
                let found = await Task.detached { Self.erased(saved, among: all, copier) }.value
                guard let self, self.turn == turn, case .saved(_, let before) = self.state, let found, let fit = found.fit else { return }
                if fit.worksOnBoth { self.state = .erased(saved, found) } else if before != fit.format { self.state = .saved(saved, wrong: fit.format) }
            }
        default: break
        }
    }

    public func copyBack() {
        guard case .erased(let saved, let volume) = state else { return }
        let copier = copier, disks = disks, facts = facts
        run(saved.volume, .copying(volume, CopyProgress(done: 0, total: saved.copy.bytes * 2, isChecking: false), isBack: true), copy: saved) { tell in
            let all = disks.mounted()
            guard let now = all.first(where: { $0.id == volume.id && $0.device == volume.device }), VolumeRules.mayEject(now, among: all), let place = facts.place(now.url) else { throw FormatTrouble.driveGone }
            guard copier.isEmpty(now.url) else { throw FormatTrouble.notEmpty }
            guard let copy = try? copier.measure(saved.folder), copy.stamp == saved.copy.stamp else { throw FormatTrouble.copyChanged }
            if let most = now.fit?.biggestFile, copy.biggest > most { throw FormatTrouble.tooBigForDrive }
            if place.free < copy.bytes { throw FormatTrouble.noRoomOnDrive }
            let report = try copier.copy(from: saved.folder, to: now.url, expecting: copy) { tell(.copying(now, $0, isBack: true)) }
            if !report.problems.isEmpty { throw FormatTrouble.incomplete(report.problems.map(\.path)) }
            if report.hasChanged { throw FormatTrouble.copyChanged }
            return .finished(now, saved)
        }
    }

    /// From a failure, back to the last step that was good.
    public func back() {
        guard case .failed(let volume, let trouble, let copy, _) = state else { return hide() }
        if let copy {
            // A copy that no longer matches is not one to rely on.
            if trouble == .driveChanged || trouble == .copyChanged { return become(.shown(volume)) }
            become(.saved(copy, wrong: nil)); disksChanged()
        } else { become(.shown(volume)) }
        disksChangedIfShown()
    }
    private func disksChangedIfShown() { if case .shown = state { disksChanged() } }

    // MARK: Rules

    /// Why this disk must not be erased, even with a good copy.
    nonisolated static func refusal(_ volume: Volume, _ all: [Volume], _ facts: any DiskFacts) -> FormatTrouble? {
        guard VolumeRules.mayEject(volume, among: all), volume.disk != nil else { return .notErasable }
        let others = VolumeRules.sharing(volume, among: all).dropFirst()
        if !others.isEmpty { return .shares(others.map(\.name)) }
        if facts.isTimeMachine(volume) { return .timeMachine }
        return facts.hasOtherParts(volume) ? .otherParts : nil
    }
    /// Every file needs a little more than its size, and a full startup disk is a problem of its own.
    nonisolated static func room(for tally: DriveTally) -> Int64 { tally.bytes + Int64(tally.files) * 4096 + 500_000_000 }

    /// The same drive, empty. Its name and number can be new, so it's found by its exact size. The user still sees its name before anything is copied.
    nonisolated static func erased(_ saved: SavedCopy, among all: [Volume], _ copier: DriveCopier) -> Volume? {
        // While the original is still there, an empty drive of the same size is a different one.
        if all.contains(where: { $0.id == saved.volume.id && $0.device == saved.volume.device && $0.format == saved.volume.format && !copier.isEmpty($0.url) }) { return nil }
        let found = all.filter { $0.diskBytes != nil && $0.diskBytes == saved.volume.diskBytes && VolumeRules.mayEject($0, among: all) && VolumeRules.sharing($0, among: all).count == 1 && copier.isEmpty($0.url) }
        return found.count == 1 ? found[0] : nil // with two of them, nobody knows which one it is
    }

    // MARK: Turns

    private struct Unfinished: Error { let folder: URL, error: any Error }
    private func become(_ new: FormatState) { task?.cancel(); turn += 1; state = new; if case .saved(let copy, _) = new { job = copy } }

    private func run(_ volume: Volume, _ first: FormatState, copy: SavedCopy? = nil,
                     _ work: @escaping @Sendable (_ tell: @escaping (FormatState) -> Void) throws -> FormatState, then: (@MainActor () -> Void)? = nil) {
        become(first)
        job = copy
        let turn = turn
        let tell: @Sendable (FormatState) -> Void = { [weak self] news in
            Task { @MainActor in if let self, self.turn == turn, self.state.isBusy { self.state = news } }
        }
        task = Task { [weak self] in
            // A sleeping Mac would stop half-way.
            let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Copying a drive")
            defer { ProcessInfo.processInfo.endActivity(activity) }
            let worker = Task.detached(priority: .userInitiated) { () -> FormatState in
                var last = Moment.now - .seconds(1)
                do {
                    return try work { news in
                        guard .now - last > Span.milliseconds(100) else { return }
                        last = .now
                        tell(news)
                    }
                } catch {
                    let folder = (error as? Unfinished)?.folder, cause = (error as? Unfinished)?.error ?? error
                    let trouble: FormatTrouble = switch cause {
                    case let t as FormatTrouble: t
                    case CopyError.full: copy == nil ? .full : .noRoomOnDrive
                    // Copying back, the copy is the source.
                    case CopyError.targetGone: copy == nil ? .folderGone : .driveGone
                    default: copy == nil ? .driveGone : .copyChanged
                    }
                    return .failed(volume, trouble, copy: copy, unfinished: folder)
                }
            }
            let end = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
            guard let self, self.turn == turn else { return }
            self.state = end
            if case .saved(let copy, _) = end { self.job = copy }
            if case .failed = end { return }
            then?()
        }
    }
}
