/// Keeps track of ejects that were started somewhere else, per disk.
/// Finder asks again every two seconds while its message is open, and all of that is one attempt to the user.
struct EjectAttempts {
    private struct Attempt { var last: ContinuousClock.Instant; var asks: [Volume.ID: Int] = [:]; var told = false; var looking = false; var others = 0; var lastOther: ContinuousClock.Instant? }
    /// After this long without a request, the next one is a new attempt.
    let quiet: Duration
    private var disks: [String: Attempt] = [:]

    init(quiet: Duration) { self.quiet = quiet }

    mutating func add(_ v: Volume, isOurs: Bool) {
        let now = ContinuousClock.now, old = disks[v.diskKey]
        var attempt = old.flatMap { now - $0.last <= quiet ? $0 : nil } ?? Attempt(last: now, looking: old?.looking ?? false)
        attempt.last = now
        attempt.asks[v.id, default: 0] += 1
        if !isOurs { attempt.others += 1; attempt.lastOther = now }
        disks[v.diskKey] = attempt
    }
    /// How often another program has asked, while it keeps asking. `nil` when it asked only once or has stopped.
    func retries(_ v: Volume, within pause: Duration) -> Int? {
        guard let a = disks[v.diskKey], a.others > 1, let last = a.lastOther, ContinuousClock.now - last <= pause else { return nil }
        return a.others
    }
    /// `false` when the user already knows, or when we are looking already.
    mutating func startLooking(_ v: Volume) -> Bool {
        guard let a = disks[v.diskKey], !a.told, !a.looking else { return false }
        disks[v.diskKey]?.looking = true
        return true
    }
    mutating func stopLooking(_ v: Volume) { disks[v.diskKey]?.looking = false }
    mutating func setTold(_ v: Volume) { disks[v.diskKey]?.told = true }
    func wasTold(_ v: Volume) -> Bool { disks[v.diskKey]?.told ?? false }
    /// macOS handles one request per volume at a time, so a second one means that the first is over.
    func wasRepeated(_ v: Volume) -> Bool { disks[v.diskKey]?.asks.values.contains { $0 > 1 } ?? false }
}
