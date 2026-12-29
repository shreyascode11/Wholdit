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
    /// macOS still counts this very start of the app as open, though not as ready.
    func isListed(_ app: EndedApp) -> Bool
    /// In the background and hidden. Returns once the app is ready. `nil` when it didn't open.
    func openOutOfSight(_ bundlePath: String) async -> pid_t?
    func isFront(_ pid: pid_t) -> Bool
}

extension EndedApp {
    init(_ app: NSRunningApplication) { self.init(pid: app.processIdentifier, name: app.localizedName ?? "", bundlePath: app.bundleURL?.path, openedAt: app.launchDate) }
}

/// What macOS says about something with the policy `prohibited`. Nearly always that is a helper, which is never ended by itself.
/// But WhatsApp and other apps made from an iPad version get it too, from the moment they are asked to quit until they are done.
struct BackgroundedApp {
    var bundlePath: String?, executable: String?, mainProgram: String?
    /// macOS has a date only for what was opened as an app.
    var wasOpened: Bool, isReady: Bool, isMeantForBackground: Bool

    var isWholeApp: Bool {
        guard wasOpened, isReady, !isMeantForBackground, let bundlePath, let executable, let mainProgram else { return false }
        func real(_ path: String) -> String { URL(fileURLWithPath: path).resolvingSymlinksInPath().path }
        return !AppPath.isNested(ProcessGuard.standardized(bundlePath)) && real(executable) == real(mainProgram)
    }
}

extension BackgroundedApp {
    init(_ app: NSRunningApplication) {
        let bundle = app.bundleURL.flatMap(Bundle.init(url:)), flag = bundle?.object(forInfoDictionaryKey: "LSBackgroundOnly")
        self.init(bundlePath: app.bundleURL?.path, executable: app.executableURL?.path, mainProgram: bundle?.executableURL?.path, wasOpened: app.launchDate != nil, isReady: app.isFinishedLaunching,
                  isMeantForBackground: (flag as? NSNumber)?.boolValue ?? (flag as? NSString)?.boolValue ?? false)
    }
}

struct RunningApps: AppControlling {
    func app(for pid: pid_t) -> AppInfo? {
        guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy != .prohibited || BackgroundedApp(app).isWholeApp else { return nil }
        return AppInfo(name: app.localizedName ?? "", bundlePath: app.bundleURL?.path, isRegular: app.activationPolicy == .regular)
    }
    func all() -> [pid_t: AppInfo] {
        Dictionary(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy != .prohibited }.compactMap { a in app(for: a.processIdentifier).map { (a.processIdentifier, $0) } }, uniquingKeysWith: { a, _ in a })
    }
    func running(bundlePath: String) -> [pid_t] {
        guard let id = Bundle(path: bundlePath)?.bundleIdentifier else { return [] }
        let path = ProcessGuard.standardized(bundlePath)
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { $0.bundleURL.map { ProcessGuard.standardized($0.path) } == path }.map(\.processIdentifier)
    }
    func terminate(_ pid: pid_t) -> Bool { NSRunningApplication(processIdentifier: pid)?.terminate() ?? false }
    func forceTerminate(_ pid: pid_t) -> Bool { NSRunningApplication(processIdentifier: pid)?.forceTerminate() ?? false }
    func activate(_ pid: pid_t) -> Bool { NSRunningApplication(processIdentifier: pid)?.activate() ?? false }
    func isListed(_ app: EndedApp) -> Bool { NSRunningApplication(processIdentifier: app.pid).map { !$0.isTerminated && !$0.isFinishedLaunching && EndedApp($0) == app } ?? false }
    func isFront(_ pid: pid_t) -> Bool { NSRunningApplication(processIdentifier: pid)?.isActive ?? false }
    func openOutOfSight(_ bundlePath: String) async -> pid_t? {
        let how = NSWorkspace.OpenConfiguration()
        how.activates = false; how.hides = true; how.addsToRecentItems = false; how.promptsUserIfNeeded = false
        let pid: pid_t? = await withCheckedContinuation { done in
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: bundlePath), configuration: how) { app, _ in done.resume(returning: app?.processIdentifier) }
        }
        // Until then, it may not hear that it should quit.
        for _ in 0..<150 { if let pid, NSRunningApplication(processIdentifier: pid)?.isFinishedLaunching != true { try? await Task.sleep(for: .milliseconds(100)) } else { break } }
        return pid
    }
    func signal(_ pid: pid_t, _ number: Int32) -> Bool { pid > 1 && kill(pid, number) == 0 }
}
