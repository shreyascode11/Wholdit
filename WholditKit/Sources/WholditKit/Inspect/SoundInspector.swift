import Foundation

/// Answers "who made that sound?" from two sources: who uses the speakers, and macOS's log for the sounds that it plays for others.
struct SoundInspector: Sendable {
    let hearing: any SoundHearing
    let log: any SoundLogReading
    let resolver: ProcessResolver
    let findApp: @Sendable (_ bundleID: String) -> String?
    let ownPID: pid_t
    var isBrowser: @Sendable (_ bundlePath: String?) -> Bool = { BrowserTabs.supports(bundlePath: $0) }
    var now: @Sendable () -> Date = { Date() }

    /// Plays beeps and notification sounds for everyone else.
    private static let helper = "/usr/sbin/systemsoundserverd"
    /// Listens for "Siri" whenever anything plays, and counts as playing itself.
    private static let siriListener = "corespeechd"

    /// What has closed isn't listed: it can't make a sound any more, and there is nothing left to do about it.
    func report(_ logged: [LoggedSound]?) -> SoundReport {
        let now = now(), heard = hearing.heard(), oldest = now.addingTimeInterval(-SoundLog.window)
        var found: [(maker: SoundMaker, key: String)] = []
        func add(_ blocker: Blocker?, _ kind: SoundMaker.Kind, _ last: Date?, app: String? = nil) {
            guard last ?? now >= oldest else { return }
            var maker = SoundMaker(id: UUID(), blocker: blocker, kind: kind, isPlaying: last == nil, age: max(0, now.timeIntervalSince(last ?? now)), notificationApp: app)
            if kind == .player, last == nil, let blocker, blocker.canBeShown, isBrowser(blocker.bundlePath) { maker.browser = blocker.quitTarget }
            found.append((maker, "\(kind) \(blocker?.isInvisible == true) \(blocker?.bundlePath ?? blocker?.displayName ?? "")"))
        }
        for sound in heard {
            guard let p = sound.process else { if sound.end == nil { add(nil, .player, nil) }; continue }
            // Of an app, its main process counts. The helper that played often ends by itself.
            if p.identity.pid == ownPID || !resolver.isRunning(p.quitTarget ?? p.identity) { continue }
            if Self.isSiri(p) { continue }
            if p.identity.executablePath == Self.helper {
                // Only when the log can't explain it. Then something was heard, but we don't know from whom.
                let isExplained = (logged ?? []).contains { $0.date > sound.start.addingTimeInterval(-2) && $0.date < (sound.end ?? now).addingTimeInterval(1) }
                if !isExplained { add(nil, .short, sound.end) }
            } else { add(blocker(p), .player, sound.end) }
        }
        for sound in logged ?? [] where sound.pid != ownPID {
            if let notification = sound.notification {
                let path = notification.app.flatMap(findApp)
                add(path.map { Blocker(id: UUID(), displayName: AppPath.appName($0), kind: .app, processes: [], evidence: [], quitTarget: nil, host: nil, bundlePath: $0) },
                    .notification, sound.date, app: path == nil ? nil : notification.app)
            } else if let maker = maker(of: sound) { add(maker, .short, sound.date) }
        }
        var seen: Set<String> = []
        let makers = found.sorted { ($0.maker.isPlaying ? -1 : $0.maker.age) < ($1.maker.isPlaying ? -1 : $1.maker.age) }.filter { seen.insert($0.key).inserted }.map(\.maker)
        let since = hearing.listeningSince
        return SoundReport(makers: makers, coversEverything: logged != nil && since.map { $0 <= oldest } ?? false, isReliable: logged != nil || since != nil)
    }

    /// Every program that uses the speakers right now, by PID.
    func playingNow() -> [pid_t: ResolvedProcess] {
        Dictionary(hearing.heard().filter { $0.end == nil }.compactMap(\.process).filter { !Self.isSiri($0) && $0.identity.pid != ownPID }.map { ($0.identity.pid, $0) }, uniquingKeysWith: { a, _ in a })
    }
    private static func isSiri(_ p: ResolvedProcess) -> Bool { AppPath.baseName(p.identity.executablePath) == siriListener && ProcessGuard.isSystemPath(p.identity.executablePath) }

    private func blocker(_ p: ResolvedProcess) -> Blocker {
        Blocker(id: UUID(), displayName: p.displayName, kind: p.kind, processes: [p.identity], evidence: [], quitTarget: p.quitTarget, host: p.host, bundlePath: p.bundlePath, isInvisible: p.isInvisible)
    }
    /// `nil` when it has closed. The number in the log can belong to a newer program by now.
    private func maker(of sound: LoggedSound) -> Blocker? {
        resolver.resolve(sound.pid).flatMap { TimeInterval($0.identity.startSeconds) <= sound.date.timeIntervalSince1970 ? blocker($0) : nil }
    }
}
