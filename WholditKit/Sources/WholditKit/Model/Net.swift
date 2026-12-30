import Foundation

/// Parts of macOS that people know under another name, or not at all.
public enum NetService: Sendable, Hashable {
    case iCloud, update, timeMachine
    /// Loads things for other apps, and macOS doesn't say for which.
    case downloads
    /// `kernel_task`. Network drives are read and written by it.
    case core

    /// Only for programs in macOS's own folders. Anyone can name a file "cloudd".
    init?(program: String) {
        guard ProcessGuard.isSystemPath(ProcessGuard.standardized(program)) else { return nil }
        switch AppPath.baseName(program) {
        case "cloudd", "bird", "cloudphotod": self = .iCloud
        case "softwareupdated": self = .update
        case "backupd": self = .timeMachine
        case "nsurlsessiond": self = .downloads
        default: return nil
        }
    }
}

/// What one app moved, helpers included, in bytes per second.
public struct NetUse: Sendable, Identifiable {
    public let id: UUID
    /// `nil` when it closed before it could be named.
    public let blocker: Blocker?
    public let service: NetService?
    public let down, up: Double
    var total: Double { down + up }
}

public struct NetReport: Sendable {
    /// Those that use the most first, five at most. Tiny ones are left out.
    public let uses: [NetUse]
    /// `false` when macOS gave no usable answer, so an empty list means nothing.
    public let isReliable: Bool
    public let hasVPN: Bool
    /// Some time has passed, so "right now" would be wrong.
    public var isOld = false

    /// Only when it's clearly ahead of the next one.
    public var leader: NetUse? { uses.first.flatMap { first in uses.count == 1 || first.total >= uses[1].total * 1.5 ? first : nil } }
    var aged: NetReport { var r = self; r.isOld = true; return r }
}
