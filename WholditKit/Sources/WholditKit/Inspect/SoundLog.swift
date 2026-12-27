import Foundation

protocol SoundLogReading: Sendable {
    /// `nil` when macOS doesn't let us read its log, for example for users who aren't admins.
    func sounds() async -> [LoggedSound]?
}

/// Beeps and notifications are played by one macOS helper, whoever asked for them. Only the system log says who that was.
struct SoundLog: SoundLogReading {
    /// How far back "that sound" can be. Short, so that nothing stays listed long after it went quiet.
    static let window: TimeInterval = 120
    static let predicate = #"(process == "systemsoundserverd" AND eventMessage CONTAINS "Incoming Request") OR (process == "usernoted" AND eventMessage BEGINSWITH "Presenting <NotificationRecord")"#
    var runner: any CommandRunning = CommandRunner()

    func sounds() async -> [LoggedSound]? {
        let last = "\(Int(Self.window / 60))m"
        guard let out = try? await runner.run(URL(fileURLWithPath: "/usr/bin/log"), ["show", "--last", last, "--style", "ndjson", "--predicate", Self.predicate], timeout: .seconds(8)),
              out.outcome == .exited(0) else { return nil }
        return Self.parse(out.stdout)
    }

    private struct Entry: Decodable { let timestamp, eventMessage, processImagePath: String }

    static func parse(_ data: Data) -> [LoggedSound] {
        let dates = DateFormatter()
        dates.locale = Locale(identifier: "en_US_POSIX")
        dates.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSSSSZ"
        var sounds: [LoggedSound] = [], shown: [(date: Date, app: String)] = []
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let e = try? JSONDecoder().decode(Entry.self, from: line), let date = dates.date(from: e.timestamp) else { continue }
            switch e.processImagePath {
            case "/usr/sbin/usernoted": if let app = appOfShownNotification(e.eventMessage) { shown.append((date, app)) }
            case "/usr/sbin/systemsoundserverd":
                guard let m = client.first(in: e.eventMessage), let pid = pid_t(m[1]) else { continue }
                var sound = LoggedSound(date: date, pid: pid, name: m[2])
                if sound.name == "NotificationCent" {
                    // The notification is logged a few hundredths of a second before its sound. Two apps at once could be mixed up.
                    let apps = Set(shown.filter { (0...0.5).contains(date.timeIntervalSince($0.date)) }.map(\.app))
                    sound.notification = .init(app: apps.count == 1 ? apps.first : nil)
                }
                sounds.append(sound)
            default: continue
            }
        }
        return sounds
    }

    private static let client = Pattern(#"inClientPID (\d+)\((.*?)\), inBehavior"#)
    private static let ending = Pattern(#"as (\w+) \(\[([^\[\]]*)\]\)\s*$"#)
    private static let presenting = Pattern(#"^Presenting <NotificationRecord app:"(?:_SYSTEM_CENTER_:)?([A-Za-z0-9._-]+)""#)
    /// `nil` when nothing appeared ("as none"), or when it made no sound.
    private static func appOfShownNotification(_ message: String) -> String? {
        guard let how = ending.first(in: message), how[1] != "none", how[2].contains("\"sound\""),
              let app = presenting.first(in: message) else { return nil }
        return app[1]
    }
}
