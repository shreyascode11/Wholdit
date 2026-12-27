import Foundation

/// Answers "why won't this delete?". Read-only.
public struct FileInspector: Sendable {
    private let scanner: any OpenFileScanning
    private let builder: BlockerBuilder
    private let apps: any AppControlling
    private let tree: TreeWalk
    private let images: any DiskImageReading

    public init() { self.init(scanner: LsofScanner(), resolver: ProcessResolver(), apps: RunningApps()) }
    init(scanner: any OpenFileScanning, resolver: ProcessResolver, apps: any AppControlling, tree: TreeWalk = TreeWalk(), images: any DiskImageReading = DiskImages()) {
        self.scanner = scanner; self.builder = BlockerBuilder(resolver: resolver); self.apps = apps; self.tree = tree; self.images = images
    }

    /// `progress` gets the number of items checked so far, for big folders.
    public func inspect(_ url: URL, progress: @escaping @Sendable (Int) -> Void = { _ in }) async -> Diagnosis {
        func only(_ findings: [Finding], _ completeness: Completeness = .complete) -> Diagnosis { Diagnosis(target: .item(url), findings: findings, completeness: completeness) }
        let facts: ItemFacts
        do { facts = try ItemFacts.read(url) } catch ItemFacts.Problem.missing { return only([Finding(reason: .missing, remedy: .explainOnly)]) } catch {
            return only([], .partial("macOS won't let me look there"))
        }
        if let reason = facts.finalReason { return only([Finding(reason: reason, remedy: .explainOnly)]) }
        // Deleting a shortcut has nothing to do with who has the original open.
        if facts.kind == .shortcut { return only(Self.lockFindings(facts, TreeReport()) + facts.otherFindings) }

        let isFolder = facts.kind != .file
        let (scan, report) = await both({ [scanner] in isFolder ? await scanner.folder(url) : await scanner.file(url) },
                                        { [tree] in isFolder ? await tree.walk(url, progress: progress) : TreeReport() })

        var rows = scan.processes
        if facts.kind == .app {
            for pid in apps.running(bundlePath: url.path) where !rows.contains(where: { $0.pid == pid }) {
                rows.append(OpenFileProcess(pid: pid, command: "", user: "", files: []))
            }
        }
        // Locks and permissions first: macOS lets you delete an open file, so "open" is not always the real reason.
        var findings = Self.lockFindings(facts, report) + facts.otherFindings
        if report.refused > 0 { findings.append(Finding(reason: .noPermissionInside(count: report.refused), remedy: .explainOnly)) }
        let holders = builder.blockers(from: rows, app: facts.kind == .app ? url.path : nil)
        let disks = await images.mountPoints(of: url)
        // They all eject together, so one button is enough.
        if let disk = disks.first { findings.append(Finding(reason: .openAsDisk(disk.lastPathComponent), remedy: .eject(disk))) }
        // Parts of macOS, such as Notification Center, read texts from every app. That never stops an app from being deleted.
        findings += holders.filter { facts.kind != .app && disks.isEmpty || $0.kind != .system }.map(Self.finding)
        return only(findings, Self.completeness(scan.status, report))
    }

    /// What is in the Trash and open. Locks can't be seen from outside, so "nothing found" says nothing about those.
    public func inspectTrash() async -> Diagnosis {
        let scan = await scanner.trash()
        return Diagnosis(target: .item(Trash.folder), findings: builder.blockers(from: scan.processes).map(Self.finding), completeness: Self.completeness(scan.status, TreeReport()))
    }

    private static func lockFindings(_ facts: ItemFacts, _ report: TreeReport) -> [Finding] {
        let isLocked = ItemFacts.isLocked(facts.flags), isMine = facts.owner == facts.user
        let mine = (isLocked && isMine ? [facts.item] : []) + report.locked
        let others = (isLocked && !isMine ? 1 : 0) + report.lockedByOthers
        var out: [Finding] = []
        if !mine.isEmpty { out.append(Finding(reason: .locked(itself: isLocked && isMine ? facts.kind : nil, inside: report.locked.count), remedy: .unlock(mine))) }
        if others > 0 { out.append(Finding(reason: .lockedByOther(count: others), remedy: .explainOnly)) }
        return out
    }

    private static func completeness(_ scan: ScanStatus, _ tree: TreeReport) -> Completeness {
        for status in [scan, tree.status] {
            switch status {
            case .finished: continue
            case .timedOut: return .partial("it took too long")
            case .cancelled: return .partial("it was cancelled")
            case .failed: return .partial("macOS didn't let me see everything")
            }
        }
        return tree.unreadableFolders > 0 ? .partial("some folders inside can't be opened") : .complete
    }

    private static func finding(_ blocker: Blocker) -> Finding {
        let remedy: Remedy = if blocker.kind == .shell { blocker.host.map { .reveal($0.identity) } ?? .explainOnly }
        else if blocker.quitTarget != nil { .quit(blocker) }
        else { .explainOnly }
        return Finding(reason: .heldBy(blocker), remedy: remedy)
    }
}
