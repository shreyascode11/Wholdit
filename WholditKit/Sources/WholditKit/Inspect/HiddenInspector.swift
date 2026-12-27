import class AppKit.NSWorkspace
import CoreGraphics
import Foundation

protocol WindowReading: Sendable {
    /// Apps with an icon in the Dock that have finished opening.
    func openApps() -> [pid_t]
    /// Apps with an icon in the Dock that count as not finished opening. macOS says the same about apps that it closed by itself.
    func unfinishedApps() -> [EndedApp]
    /// On every desktop, also minimised and hidden ones. `nil` when macOS gives no answer.
    func windows() -> [WindowFacts]?
    func displays() -> [CGRect]
}

/// Answers "what is open that I can't see?". Read-only.
public struct HiddenInspector: Sendable {
    /// Younger ones may still be opening, or are in the middle of a short job.
    static let youngest: TimeInterval = 60

    private let processes: any ProcessInspecting
    private let windows: any WindowReading
    private let builder: BlockerBuilder
    private let now: @Sendable () -> Date

    public init() { self.init(processes: SystemProcesses(), windows: SystemWindows(), resolver: ProcessResolver(), now: { Date() }) }
    init(processes: any ProcessInspecting, windows: any WindowReading, resolver: ProcessResolver, now: @escaping @Sendable () -> Date) {
        self.processes = processes; self.windows = windows; builder = BlockerBuilder(resolver: resolver); self.now = now
    }

    public func look() async -> HiddenReport {
        // When another copy runs, the dot is right.
        let inUse = Set(windows.openApps().compactMap { processes.snapshot(of: $0) }.compactMap { AppPath.outermostApp(in: $0.identity.executablePath) })
        let ended = windows.unfinishedApps().filter { app in processes.snapshot(of: app.pid) == nil && !(app.bundlePath.map(inUse.contains) ?? false) }.sorted { $0.name < $1.name }
        let invisible = invisibleCopies(), seen = windows.windows(), displays = windows.displays()
        guard let invisible, let seen, !seen.isEmpty, !displays.isEmpty else { return HiddenReport(apps: invisible.map(old) ?? [], isReliable: false, ended: ended) }
        let withWindow = Set(seen.filter { !Self.isNoWindow($0, displays) }.map(\.owner)), known = Set(invisible.flatMap(\.blocker.processes).map(\.pid))
        let empty = windows.openApps().filter { !withWindow.contains($0) && !known.contains($0) }.compactMap(app)
        return HiddenReport(apps: old(invisible) + old(empty), isReliable: true, ended: ended)
    }

    /// Of any age. `nil` when macOS gives no answer.
    func invisibleCopies() -> [HiddenApp]? {
        let all = processes.all()
        guard !all.isEmpty else { return nil }
        return all.filter { pid in processes.snapshot(of: pid).map { InvisibleCopy.matches($0.identity, processes) } ?? false }.compactMap(app)
    }

    private func old(_ apps: [HiddenApp]) -> [HiddenApp] { apps.filter { $0.age >= Self.youngest }.sorted { $0.age > $1.age } }

    /// Each one by itself, because two copies of Chrome are two things to close. Only what may be asked to quit.
    private func app(_ pid: pid_t) -> HiddenApp? {
        guard let blocker = builder.blockers(from: [OpenFileProcess(pid: pid, command: "", user: "", files: [])]).first, blocker.kind == .app,
              let target = blocker.quitTarget, target.pid == pid else { return nil }
        return HiddenApp(blocker: blocker, age: max(0, now().timeIntervalSince1970 - TimeInterval(target.startSeconds)))
    }

    /// Every app owns a few invisible strips as wide as a display, for its menus. Anything else counts as a window,
    /// also when it's closed and only kept in memory, because from outside that looks the same as a minimised one.
    static func isNoWindow(_ window: WindowFacts, _ displays: [CGRect]) -> Bool {
        let frame = window.frame
        return displays.contains { display in
            guard abs(display.minX - frame.minX) < 1 else { return false }
            let isMenuBar = frame.height <= 50 && abs(display.minY - frame.minY) < 1 && abs(display.width - frame.width) < 1
            // macOS makes these in every app where text was typed, and never shows them there.
            let isTextHelper = !window.isOnScreen && [500, 64].contains(frame.width) && frame.width == frame.height && abs(display.maxY - 500 - frame.minY) < 1
            return isMenuBar || isTextHelper
        }
    }
}

/// Needs no permission, because it never asks for titles or pictures.
struct SystemWindows: WindowReading {
    func openApps() -> [pid_t] {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.isFinishedLaunching }.map(\.processIdentifier)
    }
    func unfinishedApps() -> [EndedApp] {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isFinishedLaunching && !$0.isTerminated }.map(EndedApp.init).filter { !$0.name.isEmpty }
    }
    func windows() -> [WindowFacts]? {
        (CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]])?.compactMap { window in
            guard let owner = window[kCGWindowOwnerPID as String] as? pid_t else { return nil }
            // Without a place it still counts as a window. It's better to miss an app than to say something wrong about it.
            let frame = (window[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
            return WindowFacts(owner: owner, frame: frame ?? .infinite, isOnScreen: window[kCGWindowIsOnscreen as String] as? Bool ?? false)
        }
    }
    func displays() -> [CGRect] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map(CGDisplayBounds)
    }
}
