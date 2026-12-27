import class AppKit.NSRunningApplication
import class AppKit.NSWorkspace
import Foundation

/// Answers "who is using my camera, my microphone or my screen?". Read-only.
public struct SensorInspector: Sendable {
    static let controlCenter = "/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter"
    /// Something that ended stays listed this long.
    static let recent: TimeInterval = 120
    /// Shorter ones are a screenshot, or a check whether there is a camera.
    static let shortest: TimeInterval = 1

    let log: any SensorLogReading
    let cameraIsOn: @Sendable () -> Bool?
    let resolver: ProcessResolver
    /// Of an app by its identifier, as macOS writes it down.
    let running: @Sendable (_ app: String) -> [pid_t]
    let findApp: @Sendable (_ app: String) -> String?
    let now: @Sendable () -> Date
    /// Whether this macOS is one of those that were seen to write these lines. On others, no lines mean nothing.
    var writesItDown = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
    /// The log can be a moment later than the camera.
    var pause: Span = .milliseconds(800)

    public init() {
        self.init(log: SensorLog(), cameraIsOn: { Cameras.isOn() }, resolver: ProcessResolver(),
                  running: { NSRunningApplication.runningApplications(withBundleIdentifier: $0).map(\.processIdentifier) },
                  findApp: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)?.path }, now: { Date() })
    }
    init(log: any SensorLogReading, cameraIsOn: @escaping @Sendable () -> Bool?, resolver: ProcessResolver, running: @escaping @Sendable (String) -> [pid_t], findApp: @escaping @Sendable (String) -> String?, now: @escaping @Sendable () -> Date) {
        self.log = log; self.cameraIsOn = cameraIsOn; self.resolver = resolver; self.running = running; self.findApp = findApp; self.now = now
    }

    public func look() async -> SensorReport {
        let first = report(await log.entries())
        guard first.on.contains(where: { $0.blocker == nil }) else { return first }
        try? await Task.sleep(for: pause)
        return report(await log.entries())
    }

    private struct Period { let use: SensorEntry.Use; let start: Date; var end: Date? }

    func report(_ entries: [SensorEntry]?) -> SensorReport {
        let now = now(), camera = cameraIsOn()
        // Only what the Control Center of now has written. An older one can't have said that something ended.
        let written = (entries ?? []).filter { e in resolver.resolve(e.writer).map { $0.identity.executablePath == Self.controlCenter && TimeInterval($0.identity.startSeconds) <= e.date.timeIntervalSince1970 } ?? false }
        var open: [SensorEntry.Use: Date] = [:], past: [Period] = []
        for entry in written {
            for (use, start) in open where !entry.uses.contains(use) { open[use] = nil; past.append(Period(use: use, start: start, end: entry.date)) }
            for use in entry.uses where open[use] == nil {
                // At the end of a call it can go off and on again within a few hundredths of a second.
                let same = past.lastIndex { $0.use == use && entry.date.timeIntervalSince($0.end ?? entry.date) < Self.shortest }
                open[use] = same.map { past.remove(at: $0).start } ?? entry.date
            }
        }
        if camera == false { open = open.filter { $0.key.sensor != .camera } } // the camera knows best

        var uses: [SensorUse] = Dictionary(grouping: open, by: \.key.app).map { app, uses in
            // The one that came last, so that the time is true for all of them.
            SensorUse(id: UUID(), blocker: blocker(app), sensors: uses.map(\.key.sensor).sorted(), age: uses.map(\.value).max().map { max(0, now.timeIntervalSince($0)) }, ended: nil)
        }.sorted { ($0.sensors.first ?? .screen, $0.age ?? 0) < ($1.sensors.first ?? .screen, $1.age ?? 0) }
        if camera == true, !uses.contains(where: { $0.sensors.contains(.camera) }) { uses.insert(SensorUse(id: UUID(), blocker: nil, sensors: [.camera], age: nil, ended: nil), at: 0) }

        let over = past.filter { p in p.end.map { now.timeIntervalSince($0) < Self.recent && $0.timeIntervalSince(p.start) >= Self.shortest } == true && open[p.use] == nil }
        uses += Dictionary(grouping: over, by: \.use.app).compactMap { app, periods in
            periods.compactMap(\.end).max().map { end in SensorUse(id: UUID(), blocker: blocker(app), sensors: Set(periods.map(\.use.sensor)).sorted(), age: nil, ended: max(0, now.timeIntervalSince(end))) }
        }.sorted { ($0.ended ?? 0) < ($1.ended ?? 0) }
        return SensorReport(uses: uses, isReliable: !written.isEmpty || entries != nil && writesItDown && nothingWasMissed(now))
    }
    /// After a start of the Mac there are no lines yet. That means "nobody" when we've read everything since then.
    private func nothingWasMissed(_ now: Date) -> Bool {
        running("com.apple.controlcenter").contains { pid in
            resolver.resolve(pid).map { $0.identity.executablePath == Self.controlCenter && now.timeIntervalSince1970 - TimeInterval($0.identity.startSeconds) < SensorLog.window } ?? false
        }
    }

    private func blocker(_ app: String) -> Blocker {
        let copies = running(app), found = BlockerBuilder(resolver: resolver).blockers(from: copies.map { OpenFileProcess(pid: $0, command: "", user: "", files: []) })
        if found.count == 1, copies.count == 1 { return found[0] }
        // With several copies, macOS doesn't say which one it is. So it's named, and there is no button that could close the wrong one.
        let path = found.first?.bundlePath ?? findApp(app)
        return Blocker(id: UUID(), displayName: path.map(AppPath.appName) ?? app, kind: found.first?.kind ?? (path == nil ? .unknown : .app), processes: found.flatMap(\.processes), evidence: [], quitTarget: nil, host: nil, bundlePath: path)
    }
}
