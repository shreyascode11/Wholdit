import Foundation
import Observation

/// Whether there is a newer Wholdit. It never downloads or installs one.
@MainActor @Observable public final class UpdateModel {
    /// The answer to "Check Now". Checks that nobody asked for stay silent.
    public enum Answer: Sendable { case newest, available, failed }

    public let current: String
    public private(set) var available: AppVersion?
    public private(set) var isChecking = false
    public private(set) var result: Answer?
    /// On until someone turns it off. Off means that Wholdit only goes online for "Check Now".
    public var isOn: Bool {
        didSet {
            guard isOn != oldValue else { return }
            store.set(isOn, forKey: Key.isOn)
            result = nil
            if isOn { store.removeObject(forKey: Key.next) } else { remember(nil) }
        }
    }

    private enum Key { static let isOn = "looksForUpdates", next = "nextUpdateCheck", version = "newestVersion" }
    private static let day: TimeInterval = 24 * 3600, hour: TimeInterval = 3600
    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let fetch: @Sendable () async throws -> Data
    @ObservationIgnored private var asking: Task<AppVersion?, Never>?

    /// The real one, which goes online.
    public static func live(current: String) -> UpdateModel { UpdateModel(current: current, store: .standard, now: Date.init, fetch: UpdateCheck.fetch) }

    init(current: String, store: UserDefaults, now: @escaping () -> Date, fetch: @escaping @Sendable () async throws -> Data) {
        self.current = current; self.store = store; self.now = now; self.fetch = fetch
        let isOn = store.object(forKey: Key.isOn) as? Bool ?? true
        self.isOn = isOn
        // After an update, the version from last time is the one that's running.
        if isOn, let known = store.string(forKey: Key.version).flatMap(AppVersion.init), isNewer(known) { available = known }
    }

    /// At most once a day. After a failed try, again an hour later: at login there may be no internet yet.
    public func checkIfDue() async {
        guard isOn, AppVersion(current) != nil, isDue, asking == nil else { return }
        let newest = await ask()
        guard isOn, let newest else { return } // switched off in the meantime
        remember(newest)
    }

    /// The button. It works while the daily check is off, too.
    public func checkNow() async {
        guard !isChecking else { return }
        (isChecking, result) = (true, nil)
        let newest = await ask()
        if let newest { remember(newest) }
        result = newest.map { isNewer($0) ? .available : .newest } ?? .failed
        isChecking = false
    }

    /// The settings were closed, so the answer is old news.
    public func forgetAnswer() { result = nil }

    /// Far in the future means that the clock was wrong then.
    private var isDue: Bool {
        guard let next = store.object(forKey: Key.next) as? Date else { return true }
        return now() >= next || next.timeIntervalSince(now()) > Self.day
    }

    /// `nil` when there was no usable answer. Two askers at the same time share one.
    private func ask() async -> AppVersion? {
        if let asking { return await asking.value }
        let task = Task { [fetch] in (try? await fetch()).flatMap(AppVersion.init(answer:)) }
        asking = task
        let newest = await task.value
        asking = nil
        store.set(now() + (newest == nil ? Self.hour : Self.day), forKey: Key.next)
        return newest
    }

    private func isNewer(_ version: AppVersion) -> Bool { AppVersion(current).map { version > $0 } ?? false }
    private func remember(_ version: AppVersion?) {
        available = version.flatMap { isNewer($0) ? $0 : nil }
        if let available { store.set(available.description, forKey: Key.version) } else { store.removeObject(forKey: Key.version) }
    }
}

#if DEBUG
extension UpdateModel {
    /// Made-up answers, for looking at the design. They never go online, and nothing is saved.
    public static func samples() -> [(name: String, model: UpdateModel)] {
        func model(_ name: String, _ available: String? = nil, _ result: Answer? = nil, isChecking: Bool = false) -> (String, UpdateModel) {
            let m = UpdateModel(current: "0.6.0", store: UserDefaults(suiteName: "wholdit.samples")!, now: Date.init) { throw URLError(.notConnectedToInternet) }
            (m.available, m.result, m.isChecking) = (available.flatMap { AppVersion($0) }, result, isChecking)
            return (name, m)
        }
        return [model("quiet"), model("update", "0.7.0"), model("newest", nil, .newest), model("checking", isChecking: true), model("no-answer", nil, .failed)]
    }
}
#endif
