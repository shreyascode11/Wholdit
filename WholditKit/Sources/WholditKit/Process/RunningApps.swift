import Darwin
// The only AppKit types the engine needs. No views, no UI.
import class AppKit.NSRunningApplication
import class AppKit.NSWorkspace
import Foundation

struct AppInfo: Sendable, Hashable {
    let name: String
    let bundlePath: String?
    let isRegular: Bool
}

/// Internal on purpose: the only public way to end a process is `ProcessActions`, which checks first.
protocol AppControlling: Sendable {
    func app(for pid: pid_t) -> AppInfo?
    /// Everything macOS counts as a running app.
    func all() -> [pid_t: AppInfo]
    /// Running copies of exactly this app, not of another copy elsewhere.
    func running(bundlePath: String) -> [pid_t]
    /// `true` means the request was sent, not that the app quit.
    func terminate(_ pid: pid_t) -> Bool
    func forceTerminate(_ pid: pid_t) -> Bool
    func signal(_ pid: pid_t, _ number: Int32) -> Bool
    func activate(_ pid: pid_t) -> Bool
}

struct RunningApps: AppControlling {
    func app(for pid: pid_t) -> AppInfo? {
        guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy != .prohibited else { return nil }
        return AppInfo(name: app.localizedName ?? "", bundlePath: app.bundleURL?.path, isRegular: app.activationPolicy == .regular)
    }
    func all() -> [pid_t: AppInfo] {
        Dictionary(NSWorkspace.shared.runningApplications.compactMap { a in app(for: a.processIdentifier).map { (a.processIdentifier, $0) } }, uniquingKeysWith: { a, _ in a })
    }
    func running(bundlePath: String) -> [pid_t] {
        guard let id = Bundle(path: bundlePath)?.bundleIdentifier else { return [] }
        let path = ProcessGuard.standardized(bundlePath)
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { $0.bundleURL.map { ProcessGuard.standardized($0.path) } == path }.map(\.processIdentifier)
    }
    func terminate(_ pid: pid_t) -> Bool { NSRunningApplication(processIdentifier: pid)?.terminate() ?? false }
    func forceTerminate(_ pid: pid_t) -> Bool { NSRunningApplication(processIdentifier: pid)?.forceTerminate() ?? false }
    func activate(_ pid: pid_t) -> Bool { NSRunningApplication(processIdentifier: pid)?.activate() ?? false }
    func signal(_ pid: pid_t, _ number: Int32) -> Bool { pid > 1 && kill(pid, number) == 0 }
}
