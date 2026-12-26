import class AppKit.NSWorkspace
import Foundation
import Observation

/// What "Who made that sound?" on the start screen shows. Its buttons only show things and never close anything.
@MainActor @Observable public final class SoundModel {
    /// `nil` until the first look is done.
    public internal(set) var report: SoundReport?
    /// The log is only read while someone can see the answer.
    @ObservationIgnored public var isShown = false

    private let inspector: SoundInspector
    private let quitter: any ProcessQuitting
    /// The log needs a moment to get the entry for a sound that has just started.
    private let pause: Duration
    @ObservationIgnored private var logged: [LoggedSound]?
    @ObservationIgnored private var isLooking = false
    /// Something was heard while we were looking.
    @ObservationIgnored private var hasNews = false

    public convenience init() {
        self.init(inspector: SoundInspector(hearing: SoundWatcher(), log: SoundLog(), resolver: ProcessResolver(),
                                            findApp: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)?.path }, ownPID: getpid()),
                  quitter: ProcessActions(), pause: .milliseconds(400))
    }
    init(inspector: SoundInspector, quitter: any ProcessQuitting, pause: Duration) { self.inspector = inspector; self.quitter = quitter; self.pause = pause }

    public func start() {
        inspector.hearing.start { [weak self] in Task { @MainActor in self?.heardSomething() } }
    }
    private func heardSomething() { if isShown { look(after: pause) } }

    public func refresh() { look(after: .zero) }
    private func look(after pause: Duration) {
        // Never starts over, or steady news would keep the answer away.
        guard !isLooking else { hasNews = true; return }
        isLooking = true
        Task { [weak self, inspector] in
            try? await Task.sleep(for: pause)
            self?.hasNews = false
            let logged = await inspector.log.sounds()
            guard let self else { return }
            self.logged = logged
            report = inspector.report(logged)
            isLooking = false
            if hasNews, isShown { look(after: self.pause) }
        }
    }
    /// Only the times. Costs nothing.
    public func updateAges() { if report != nil { report = inspector.report(logged) } }

    public func show(_ maker: SoundMaker) { if let id = maker.showTarget { Task { [quitter] in _ = await quitter.show(id) } } }
    public func openNotificationSettings(_ maker: SoundMaker) { if let url = Self.settings(for: maker) { NSWorkspace.shared.open(url) } }

    nonisolated static func settings(for maker: SoundMaker) -> URL? {
        guard let app = maker.notificationApp else { return nil }
        var url = URLComponents(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
        url?.queryItems = [URLQueryItem(name: "id", value: app)]
        return url?.url
    }
}
