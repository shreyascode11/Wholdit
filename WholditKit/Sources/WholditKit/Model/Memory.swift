import Foundation

/// How hard it is for macOS to find memory. The same number that Activity Monitor draws in green, yellow and red.
public enum MemoryPressure: Sendable, Comparable {
    case normal, warning, critical

    /// Apple's `DISPATCH_MEMORYPRESSURE_NORMAL`, `WARN` and `CRITICAL`. Anything else is no answer, and never "normal".
    init?(raw: UInt32?) {
        switch raw {
        case 1: self = .normal
        case 2: self = .warning
        case 4: self = .critical
        default: return nil
        }
    }
}

/// How much memory one app has, helpers included.
public struct MemoryUse: Sendable, Identifiable {
    public let id: UUID
    /// `nil` when it closed before it could be named.
    public let blocker: Blocker?
    public let service: HeatService?
    let bytes: Double

    public var quitTarget: ProcessIdentity? { service == nil ? blocker?.quitTargetOfApp : nil }
}

public struct MemoryReport: Sendable {
    /// `nil` when macOS gave no answer.
    public let pressure: MemoryPressure?
    /// The biggest first, three at most. Empty when the memory is fine, because then nobody has to close anything.
    public let uses: [MemoryUse]
    /// Only to say that it's normal. It decides nothing: a Mac can have gigabytes of it and be fine.
    let swap: UInt64?
    /// Everything that ran, to see afterwards what came back.
    let pids: [pid_t]
    /// Some time has passed, so "is" would be wrong.
    public var isOld = false

    public var isHigh: Bool { pressure.map { $0 > .normal } ?? false }
    var aged: MemoryReport { var r = self; r.isOld = true; return r }

    static let most = 3
    init(_ pressure: MemoryPressure?, _ all: [MemoryUse] = [], swap: UInt64? = nil, pids: [pid_t] = []) {
        self.pressure = pressure
        (self.swap, self.pids) = (swap, pids)
        uses = pressure.map { $0 > .normal } == true ? Array(all.sorted { $0.bytes > $1.bytes }.prefix(Self.most)) : []
    }
}
