import class AppKit.NSWorkspace
import CoreGraphics
import Foundation

protocol WindowReading: Sendable {
    /// Apps with an icon in the Dock that have finished opening.
    func openApps() -> [pid_t]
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
        let invisible = invisibleCopies(), seen = windows.windows(), displays = windows.displays()
        guard let invisible, let seen, !seen.isEmpty, !displays.isEmpty else { return HiddenReport(apps: invisible.map(old) ?? [], isReliable: false) }
        let withWindow = Set(seen.filter { !Self.isMenuBar($0.frame, displays) }.map(\.owner)), known = Set(invisible.flatMap(\.blocker.processes).map(\.pid))
        let empty = windows.openApps().filter { !withWindow.contains($0) && !known.contains($0) }.compactMap(app)
        return HiddenReport(apps: old(invisible) + old(empty), isReliable: true)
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
    static func isMenuBar(_ frame: CGRect, _ displays: [CGRect]) -> Bool {
        frame.height <= 50 && displays.contains { abs($0.minX - frame.minX) < 1 && abs($0.minY - frame.minY) < 1 && abs($0.width - frame.width) < 1 }
    }
}

/// Needs no permission, because it never asks for titles or pictures.
struct SystemWindows: WindowReading {
    func openApps() -> [pid_t] {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.isFinishedLaunching }.map(\.processIdentifier)
    }
    func windows() -> [WindowFacts]? {
        (CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]])?.compactMap { window in
            guard let owner = window[kCGWindowOwnerPID as String] as? pid_t else { return nil }
            // Without a place it still counts as a window. It's better to miss an app than to say something wrong about it.
            let frame = (window[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
            return WindowFacts(owner: owner, frame: frame ?? .infinite)
        }
    }
    func displays() -> [CGRect] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map(CGDisplayBounds)
    }
}
