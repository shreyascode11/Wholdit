import Darwin
import Foundation

/// Enough to tell a process from a later one that got the same PID.
public struct ProcessIdentity: Sendable, Hashable {
    public let pid: pid_t
    public let startSeconds: UInt64
    public let startMicroseconds: UInt64
    /// Empty when macOS won't tell us. `ProcessGuard` refuses those.
    public let executablePath: String
    public let userID: uid_t
}

public struct ProcessSnapshot: Sendable, Hashable {
    public let identity: ProcessIdentity
    public let parentPID: pid_t
}

public protocol ProcessInspecting: Sendable {
    /// `nil` means the process is gone.
    func snapshot(of pid: pid_t) -> ProcessSnapshot?
}

/// Uses `sysctl`, because `proc_pidinfo` fails for other users' processes (see FINDINGS.md).
public struct SystemProcesses: ProcessInspecting {
    public init() {}

    public func snapshot(of pid: pid_t) -> ProcessSnapshot? {
        guard pid >= 0 else { return nil }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        // A missing PID is reported as success with size 0.
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0, info.kp_proc.p_pid == pid else { return nil }
        guard Int32(info.kp_proc.p_stat) != SZOMB else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return ProcessSnapshot(
            identity: ProcessIdentity(
                pid: pid,
                startSeconds: UInt64(start.tv_sec),
                startMicroseconds: UInt64(start.tv_usec),
                executablePath: length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : "",
                userID: info.kp_eproc.e_ucred.cr_uid),
            parentPID: info.kp_eproc.e_ppid)
    }
}
