/// How Plunk feels about what is on screen. Decided here, so Plunk can't celebrate something that didn't happen.
public enum Mood: Sendable, Hashable, CaseIterable {
    case idle
    /// Something is being dragged over.
    case eager
    case looking
    case found
    /// Something was asked to quit.
    case working
    /// Only after a fix that was checked.
    case popped
    case sorry
}

extension DriveState {
    public var mood: Mood {
        switch self {
        case .idle, .confirming: .idle
        case .inspecting: .looking
        case .blocked(let p): p.blockers.isEmpty ? .sorry : .found
        case .waiting: .working
        case .done: .popped
        case .failed: .sorry
        }
    }
}

extension FileState {
    public var mood: Mood {
        switch self {
        case .idle, .clear: .idle
        case .inspecting: .looking
        case .found(let p) where p.isFinal && p.findings.isEmpty: .idle
        case .found(let p): p.isFinal || p.findings.isEmpty ? .sorry : .found
        case .confirmingUnlock: .found
        case .waiting: .working
        case .free: .popped
        }
    }
}

extension FormatState {
    public var mood: Mood {
        switch self {
        case .idle, .shown, .saved: .idle
        case .measuring, .copying, .rechecking: .looking
        case .erased: .found
        case .finished: .popped
        case .failed(_, .nothingOnIt, _, _): .idle
        case .failed: .sorry
        }
    }
}

extension PortModel {
    public var mood: Mood {
        switch state {
        case .idle: .idle
        case .checking: hasClosedSomething ? .working : .looking
        // Closing something didn't free the port, for example because it was started again.
        case .held(let r): r.holders.isEmpty || hasClosedSomething ? .sorry : .found
        case .waiting: .working
        // A port that was free all along is no reason for a pop.
        case .free: hasClosedSomething ? .popped : .idle
        case .clearing: .idle
        }
    }
}
