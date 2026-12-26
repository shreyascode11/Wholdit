import Darwin
import Foundation
import os

struct TreeReport: Sendable {
    var items = 0
    var locked: [FileID] = []
    /// Locked by someone else, so we can't unlock them.
    var lockedByOthers = 0
    /// Not locked, but macOS says they can't be deleted.
    var refused = 0
    var unreadableFolders = 0
    var status = ScanStatus.finished
}

/// Looks at everything inside a folder without following symlinks or entering other drives. Read-only.
struct TreeWalk: Sendable {
    var timeout: Duration = .seconds(15)

    func walk(_ root: URL, progress: @escaping @Sendable (Int) -> Void) async -> TreeReport {
        let stop = OSAllocatedUnfairLock(initialState: false)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { done in
                DispatchQueue.global(qos: .userInitiated).async {
                    done.resume(returning: run(root.path, isCancelled: { stop.withLock { $0 } }, progress))
                }
            }
        } onCancel: {
            stop.withLock { $0 = true }
        }
    }

    private func run(_ root: String, isCancelled: () -> Bool, _ progress: (Int) -> Void) -> TreeReport {
        var report = TreeReport()
        guard let path = strdup(root) else { report.status = .failed("not enough memory"); return report }
        defer { free(path) }
        var roots: [UnsafeMutablePointer<CChar>?] = [path, nil]
        guard let tree = fts_open(&roots, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { report.status = .failed("the folder can't be opened"); return report }
        defer { fts_close(tree) }
        let user = geteuid(), start = ContinuousClock.now
        var lastTold = start

        while let entry = fts_read(tree) {
            if report.items % 256 == 0 {
                let now = ContinuousClock.now
                if isCancelled() { report.status = .cancelled; return report }
                if now - start >= timeout { report.status = .timedOut; return report }
                if now - lastTold >= .milliseconds(500) { lastTold = now; progress(report.items) }
            }
            let item = entry.pointee, info = Int32(item.fts_info)
            if info == FTS_DP { continue } // the same folder again, on the way out
            if info == FTS_DNR { report.unreadableFolders += 1; continue } // counted on the way in
            if item.fts_level == 0 { continue } // the folder itself is checked elsewhere
            report.items += 1
            guard info != FTS_NS, info != FTS_ERR, let status = item.fts_statp?.pointee else { report.unreadableFolders += 1; continue }
            if ItemFacts.isProtected(status.st_flags) { report.refused += 1 } else if ItemFacts.isLocked(status.st_flags) {
                if status.st_uid == user { report.locked.append(FileID(path: String(cString: item.fts_path), status)) } else { report.lockedByOthers += 1 }
            } else if !ItemFacts.mayDelete(item.fts_path), item.fts_parent?.pointee.fts_statp.map({ ItemFacts.isLocked($0.pointee.st_flags) }) != true {
                report.refused += 1 // not counted when a locked folder around it is the reason
            }
        }
        return report
    }
}
