import CoreAudio
import Foundation
import os

protocol SoundHearing: Sendable {
    /// Calls back when a program starts or stops using the speakers.
    func start(_ onNews: @escaping @Sendable () -> Void)
    func heard() -> [HeardSound]
    /// `nil` when this macOS doesn't tell.
    var listeningSince: Date? { get }
}

/// Hears which programs use the speakers. macOS only tells who, never what: no sound is recorded and no permission is needed.
final class SoundWatcher: SoundHearing {
    private struct State {
        /// By Core Audio's number for the program.
        var open: [AudioObjectID: HeardSound] = [:]
        var past: [HeardSound] = []
        var since: Date?
    }
    private let state = OSAllocatedUnfairLock(initialState: State())
    private let queue = DispatchQueue(label: "dev.wholdit.sound-watcher", qos: .utility)
    /// These are only touched on `queue`.
    private nonisolated(unsafe) var devices: Set<AudioObjectID> = []
    private nonisolated(unsafe) var isWaiting = false
    private nonisolated(unsafe) var onNews: @Sendable () -> Void = {}
    private let resolver: ProcessResolver

    init(resolver: ProcessResolver = ProcessResolver()) { self.resolver = resolver }

    func heard() -> [HeardSound] { state.withLock { $0.past + $0.open.values } }
    var listeningSince: Date? { state.withLock { $0.since } }

    func start(_ onNews: @escaping @Sendable () -> Void) {
        queue.async { [self] in
            self.onNews = onNews
            guard Self.list(kAudioHardwarePropertyProcessObjectList) != nil else { return }
            state.withLock { $0.since = Date() }
            let system = AudioObjectID(kAudioObjectSystemObject)
            listen(system, kAudioHardwarePropertyProcessObjectList) { $0.lookSoon() }
            listen(system, kAudioHardwarePropertyDevices) { $0.findDevices() }
            // After a restart of the sound system, the listeners on its devices are gone.
            listen(system, kAudioHardwarePropertyServiceRestarted) { $0.devices = []; $0.findDevices() }
            findDevices()
        }
    }

    private func listen(_ id: AudioObjectID, _ what: AudioObjectPropertySelector, _ then: @escaping @Sendable (SoundWatcher) -> Void) {
        var what = Self.address(what)
        AudioObjectAddPropertyListenerBlock(id, &what, queue) { [weak self] _, _ in if let self { then(self) } }
    }
    /// Speakers and headphones say when anyone starts to use them. A program's own "is playing" news never comes for one that has just opened.
    private func findDevices() {
        let now = Self.list(kAudioHardwarePropertyDevices) ?? []
        for id in now.subtracting(devices) { listen(id, kAudioDevicePropertyDeviceIsRunningSomewhere) { $0.lookSoon() } }
        devices = now
        lookSoon()
    }
    /// The news can come a moment before the program counts as playing.
    private func lookSoon() {
        look()
        for delay in [0.05, 0.15, 0.4] { queue.asyncAfter(deadline: .now() + delay) { [weak self] in self?.look() } }
    }
    private func look() {
        guard let programs = Self.list(kAudioHardwarePropertyProcessObjectList) else { return }
        let playing = programs.filter { Self.number($0, kAudioProcessPropertyIsRunningOutput) == 1 }, before = state.withLock { Set($0.open.keys) }
        for id in before.subtracting(playing) { changed(id, isPlaying: false) }
        for id in playing.subtracting(before) { changed(id, isPlaying: true) }
        // Nobody says when a program stops while another one goes on. This runs only while something plays.
        guard !playing.isEmpty, !isWaiting else { return }
        isWaiting = true
        queue.asyncAfter(deadline: .now() + 1) { [weak self] in self?.isWaiting = false; self?.look() }
    }

    private func changed(_ id: AudioObjectID, isPlaying: Bool) {
        let now = Date()
        if isPlaying {
            guard let pid = Self.number(id, kAudioProcessPropertyPID).map(pid_t.init) else { return }
            // Right away, because a small tool can be gone in a moment.
            let sound = HeardSound(process: resolver.resolve(pid), start: now)
            state.withLock { $0.open[id] = sound }
        } else {
            state.withLock { s in
                guard var sound = s.open.removeValue(forKey: id) else { return }
                sound.end = now
                s.past.append(sound)
                s.past = s.past.suffix(200).filter { now.timeIntervalSince($0.end ?? now) < SoundLog.window }
            }
        }
        onNews()
    }

    // MARK: Core Audio

    private static func address(_ what: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: what, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
    private static func list(_ what: AudioObjectPropertySelector) -> Set<AudioObjectID>? {
        var what = address(what), size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &what, 0, nil, &size) == noErr else { return nil }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &what, 0, nil, &size, &ids) == noErr else { return nil }
        return Set(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size)).subtracting([0])
    }
    private static func number(_ id: AudioObjectID, _ what: AudioObjectPropertySelector) -> UInt32? {
        var what = address(what), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &what, 0, nil, &size, &value) == noErr ? value : nil
    }
}
