// M0 spike, read-only. Usage: chain <pid>. Prints the parent chain and what AppKit calls each step.
import AppKit
var pid = pid_t(CommandLine.arguments[1])!
while pid > 0 {
    var i = kinfo_proc(); var n = MemoryLayout<kinfo_proc>.stride; var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    guard sysctl(&mib, 4, &i, &n, nil, 0) == 0, n > 0 else { break }
    var b = [CChar](repeating: 0, count: 4096); let ok = proc_pidpath(pid, &b, 4096) > 0
    let r = NSRunningApplication(processIdentifier: pid)
    print("\(pid) uid=\(i.kp_eproc.e_ucred.cr_uid) app=\(r?.localizedName ?? "-") policy=\(r.map { "\($0.activationPolicy.rawValue)" } ?? "-") \(ok ? String(cString: b).replacingOccurrences(of: NSHomeDirectory(), with: "~") : "path unavailable")")
    if pid == 1 { break }
    pid = i.kp_eproc.e_ppid
}
