import Foundation

public struct DriveProblem: Sendable {
    public let volume: Volume
    /// The volume that is really stuck. It can be another one on the same disk.
    public let stuckName: String
    public let blockers: [Blocker]
    public let completeness: Completeness
    /// Something to say first, such as why the last step didn't work.
    public var note: String?
    /// The other drives on the same disk. They eject along with this one.
    public var others: [String] = []
}

public enum DriveState: Sendable {
    case idle
    /// Ejecting this one also ejects the others.
    case confirming(Volume, others: [String])
    case inspecting(Volume)
    case blocked(DriveProblem)
    case waiting(DriveProblem, for: Blocker, stage: WaitStage)
    case done([String])
    case failed(String)

    public var isIdle: Bool { if case .idle = self { true } else { false } }
    public var isBusy: Bool { if case .inspecting = self { true } else { false } }
    public var isDone: Bool { if case .done = self { true } else { false } }
    public var waitStage: WaitStage? { if case .waiting(_, _, let stage) = self { stage } else { nil } }
    public var problem: DriveProblem? {
        switch self {
        case .blocked(let p), .waiting(let p, _, _): p
        default: nil
        }
    }
}
