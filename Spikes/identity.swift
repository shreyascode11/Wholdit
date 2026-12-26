// M0 spike, read-only. Usage: identity <pid>...
// Which identity facts can we read, and how does AppKit name the process?
import AppKit
import Darwin

for a in CommandLine.arguments.dropFirst() {
    guard let pid = pid_t(a) else { continue }
    print("--- pid \(pid)")
    var info = kinfo_proc(); var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    let rc = sysctl(&mib, 4, &info, &size, nil, 0)
    if rc == 0, size > 0 {
        let t = info.kp_proc.p_un.__p_starttime
        print("sysctl: start=\(t.tv_sec).\(t.tv_usec) uid=\(info.kp_eproc.e_ucred.cr_uid) ppid=\(info.kp_eproc.e_ppid)")
    } else { print("sysctl: rc=\(rc) size=\(size) errno=\(errno)") }
    var b = proc_bsdinfo()
    errno = 0
    let n = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &b, Int32(MemoryLayout<proc_bsdinfo>.size))
    print("proc_pidinfo: \(n > 0 ? "start=\(b.pbi_start_tvsec).\(b.pbi_start_tvusec)" : "failed errno=\(errno)")")
    var buf = [CChar](repeating: 0, count: 4096)
    errno = 0
    let p = proc_pidpath(pid, &buf, 4096)
    print("path: \(p > 0 ? String(cString: buf) : "failed errno=\(errno)")")
    if let r = NSRunningApplication(processIdentifier: pid) {
        print("NSRunningApplication: name=\(r.localizedName ?? "nil") bundle=\(r.bundleIdentifier ?? "nil") policy=\(r.activationPolicy.rawValue) url=\(r.bundleURL?.path ?? "nil")")
    } else { print("NSRunningApplication: nil") }
}
