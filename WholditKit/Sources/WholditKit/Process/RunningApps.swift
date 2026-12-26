import Darwin
// The one AppKit type the engine needs. No views, no UI.
import class AppKit.NSRunningApplication

struct AppInfo: Sendable, Hashable {
    let name: String
    let bundlePath: String?
    let isRegular: Bool
}

/// Internal on purpose: the only public way to end a process is `ProcessActions`, which checks first.
protocol AppControlling: Sendable {
    func app(for pid: pid_t) -> AppInfo?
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
    func terminate(_ pid: pid_t) -> Bool { NSRunningApplication(processIdentifier: pid)?.terminate() ?? false }
    func forceTerminate(_ pid: pid_t) -> Bool { NSRunningApplication(processIdentifier: pid)?.forceTerminate() ?? false }
    func activate(_ pid: pid_t) -> Bool { NSRunningApplication(processIdentifier: pid)?.activate() ?? false }
    func signal(_ pid: pid_t, _ number: Int32) -> Bool { pid > 1 && kill(pid, number) == 0 }
}
