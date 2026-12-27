import CoreMediaIO
import Foundation

protocol SensorLogReading: Sendable {
    /// Oldest first. `nil` when macOS doesn't let us read its log, for example for users who aren't admins.
    func entries() async -> [SensorEntry]?
}

/// macOS writes down which app its camera, microphone and screen dots stand for. Nothing here ever opens a camera or a microphone.
actor SensorLog: SensorLogReading {
    static let predicate = #"process == "ControlCenter" AND category == "sensor-indicators" AND eventMessage BEGINSWITH "Active activity attributions changed to""#
    /// A call can be long, so the first look goes back this far. Later ones only read what is new.
    static let window: TimeInterval = 86_400

    private let runner: any CommandRunning
    private let now: @Sendable () -> Date
    private var known: [SensorEntry] = []
    private var readAt: Date?

    init(runner: any CommandRunning = CommandRunner(), now: @escaping @Sendable () -> Date = { Date() }) { self.runner = runner; self.now = now }

    func entries() async -> [SensorEntry]? {
        let start = now(), minutes = readAt.map { min(Self.window, max(0, start.timeIntervalSince($0))) / 60 + 1 } ?? Self.window / 60
        guard let out = try? await runner.run(URL(fileURLWithPath: "/usr/bin/log"), ["show", "--last", "\(Int(minutes.rounded(.up)))m", "--style", "ndjson", "--predicate", Self.predicate], timeout: .seconds(20)),
              out.outcome == .exited(0) else { return nil }
        let new = Self.parse(out.stdout).filter { !known.contains($0) }
        known = (known + new).filter { start.timeIntervalSince($0.date) < Self.window }.sorted { $0.date < $1.date }
        readAt = start
        return known
    }

    private struct Line: Decodable { let timestamp, eventMessage, processImagePath: String; let processID: pid_t }

    static func parse(_ data: Data) -> [SensorEntry] {
        let dates = DateFormatter()
        dates.locale = Locale(identifier: "en_US_POSIX")
        dates.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSSSSZ"
        return data.split(separator: UInt8(ascii: "\n")).compactMap { line in
            guard let l = try? JSONDecoder().decode(Line.self, from: line), l.processImagePath == SensorInspector.controlCenter, let date = dates.date(from: l.timestamp),
                  let list = l.eventMessage.range(of: "changed to ").map({ l.eventMessage[$0.upperBound...] }),
                  let items = try? JSONDecoder().decode([String].self, from: Data(list.utf8)) else { return nil }
            // "loc:" is there too, for the location. It has no dot and often lasts a thousandth of a second.
            let uses = items.compactMap { item -> SensorEntry.Use? in
                let parts = item.split(separator: ":", maxSplits: 1).map(String.init)
                guard parts.count == 2, let sensor = ["cam": Sensor.camera, "mic": .microphone, "scr": .screen][parts[0]] else { return nil }
                return .init(sensor: sensor, app: parts[1])
            }
            return SensorEntry(date: date, writer: l.processID, uses: Set(uses))
        }
    }
}

/// Asks every real camera whether anyone uses it. That needs no permission, and doesn't switch it on.
enum Cameras {
    /// `nil` when macOS gives no answer.
    static func isOn() -> Bool? {
        let all = CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal), main = CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain), system = CMIOObjectID(kCMIOObjectSystemObject)
        var what = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices), mScope: all, mElement: main), size: UInt32 = 0, used: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &what, 0, nil, &size) == noErr else { return nil }
        guard size > 0 else { return false }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        guard CMIOObjectGetPropertyData(system, &what, 0, nil, size, &used, &ids) == noErr else { return nil }
        func number(_ id: CMIOObjectID, _ selector: Int) -> UInt32? {
            var what = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(selector), mScope: all, mElement: main), value: UInt32 = 0, used: UInt32 = 0
            return CMIOObjectGetPropertyData(id, &what, 0, nil, 4, &used, &value) == noErr ? value : nil
        }
        let virtual: UInt32 = 0x7669_7274 // "virt": made by an app such as OBS, with no lens and no light
        let answers = ids.prefix(Int(used) / MemoryLayout<CMIOObjectID>.size).filter { number($0, kCMIODevicePropertyTransportType) != virtual }.map { number($0, kCMIODevicePropertyDeviceIsRunningSomewhere) }
        return answers.contains(1) ? true : answers.contains(nil) ? nil : false
    }
}
