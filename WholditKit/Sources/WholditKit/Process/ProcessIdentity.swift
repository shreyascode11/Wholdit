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
    /// How it was started. Can contain passwords, so never show or log it.
    func arguments(of pid: pid_t) -> [String]
    /// Everything this user runs. Empty when macOS gives no answer, because Wholdit itself is always in it.
    func all() -> [pid_t]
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

    public func all() -> [pid_t] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())]
        var size = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        size += 32 * MemoryLayout<kinfo_proc>.stride // room for some that start in between
        var list = [kinfo_proc](repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride)
        guard sysctl(&mib, 4, &list, &size, nil, 0) == 0 else { return [] }
        return list.prefix(size / MemoryLayout<kinfo_proc>.stride).map(\.kp_proc.p_pid).filter { $0 > 1 }
    }

    public func arguments(of pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &bytes, &size, nil, 0) == 0, size > 4 else { return [] }
        // Layout: count, program path, padding zeros, then the arguments, then the environment.
        let count = Int(bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        let rest = bytes[4..<size].drop { $0 != 0 }.drop { $0 == 0 }
        return rest.split(separator: 0, omittingEmptySubsequences: false).prefix(max(0, count)).map { String(decoding: $0, as: UTF8.self) }
    }
}
