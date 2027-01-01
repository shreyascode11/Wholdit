import Foundation

/// Parts of macOS that can work hard, under the names people know.
public enum HeatService: Sendable, Hashable {
    /// `WindowServer`. It draws for all apps, and macOS doesn't say for which.
    case screen
    case spotlight, photos, timeMachine
    /// `kernel_task`. Apple: it "responds to conditions that cause your CPU to become too hot", and "does not itself cause those conditions".
    case core

    /// Only for programs in macOS's own folders. Anyone can name a file "mds".
    init?(program: String) {
        guard ProcessGuard.isSystemPath(ProcessGuard.standardized(program)) else { return nil }
        switch AppPath.baseName(program) {
        case "WindowServer": self = .screen
        case "mds", "mds_stores", "mdworker", "mdworker_shared", "mdbulkimport": self = .spotlight
        case "photoanalysisd", "mediaanalysisd": self = .photos
        case "backupd": self = .timeMachine
        default: return nil
        }
    }
}

/// How much one app works, helpers included.
public struct HeatUse: Sendable, Identifiable {
    public let id: UUID
    /// `nil` when it closed before it could be named.
    public let blocker: Blocker?
    public let service: HeatService?
    /// 1 is one core that is busy all the time.
    let cores: Double
    /// Of the whole Mac, from 0 to 1.
    let share: Double

    /// Enough to be named for it.
    var isBusy: Bool { cores >= HeatReport.busyCores }
    /// Only for apps. A tool that runs in a terminal can be someone's build or server.
    public var quitTarget: ProcessIdentity? { service == nil && blocker?.kind == .app ? blocker?.quitTarget : nil }
}

public struct HeatReport: Sendable {
    /// What macOS itself says about the temperature.
    public enum Warmth: Sendable { case normal, hot }
    public enum Verdict: Sendable {
        /// macOS gave no usable answer, so nothing is known.
        case failed
        /// Most of the work is done by programs that aren't in the list.
        case hidden
        case quiet
        /// One is clearly ahead, or two are close.
        case leader, pair
        /// The Mac works, but nobody stands out.
        case spread
    }

    /// Less than this, and nobody is called busy.
    static let busyCores = 0.5
    /// Less than this of the whole Mac is quiet.
    static let busyMac = 0.15
    static let tiny = 0.1, most = 3, ahead = 1.5

    public let verdict: Verdict
    /// Those that work the most first, three at most.
    public let uses: [HeatUse]
    /// How much of the whole Mac is busy, from 0 to 1. Measured next to the list, because the list misses short programs.
    public let busy: Double
    public let warmth: Warmth
    /// Everything that ran, to see afterwards what came back.
    let pids: [pid_t]
    /// Some time has passed, so "right now" would be wrong.
    public var isOld = false

    public var isReliable: Bool { verdict != .failed }
    public var leader: HeatUse? { verdict == .leader ? uses.first : nil }
    var aged: HeatReport { var r = self; r.isOld = true; return r }

    /// `seen` is what the whole list adds up to, in cores.
    init(_ all: [HeatUse], busy: Double, seen: Double, processors: Int, warmth: Warmth, pids: [pid_t] = []) {
        let top = Array(all.filter { $0.cores >= Self.tiny }.sorted { $0.cores > $1.cores }.prefix(Self.most)), first = top.first?.cores ?? 0
        let total = busy * Double(processors), missing = total - seen
        if busy >= Self.busyMac, seen < total / 2 || missing > max(first, Double(processors) / 10) { verdict = .hidden }
        else if first < Self.busyCores { verdict = busy < Self.busyMac ? .quiet : .spread }
        else { verdict = top.count == 1 || first >= top[1].cores * Self.ahead ? .leader : .pair }
        uses = verdict == .quiet ? [] : top
        (self.busy, self.warmth, self.pids) = (busy, warmth, pids)
    }
    private init(failed: Void) { (verdict, uses, busy, warmth, pids) = (.failed, [], 0, .normal, []) }
    static let failed = HeatReport(failed: ())
}
