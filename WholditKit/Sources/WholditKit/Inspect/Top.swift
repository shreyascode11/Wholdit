import Foundation

/// Reads what `top` prints. It comes with macOS and sees the programs of all users without admin rights.
enum Top {
    struct Row: Sendable, Hashable { let pid: pid_t, cores: Double }
    struct MemoryRow: Sendable, Hashable { let pid: pid_t, bytes: Double }
    static let seconds: TimeInterval = 5
    static let tool = URL(fileURLWithPath: "/usr/bin/top")
    /// Never with `command`. Names are cut off, and a line break in one makes up a line for another program.
    static let arguments = ["-l", "2", "-s", "5", "-stats", "pid,cpu"]
    /// Memory is an amount and not a speed, so one sample is enough.
    static let memory = ["-l", "1", "-stats", "pid,mem"]

    /// Only the second sample, because the first one says 0.0 for everything. `nil` when there aren't exactly two, or when anything in it can't be read.
    static func parse(_ data: Data) -> [Row]? {
        table(data, column: "%CPU", samples: 2) { text in
            guard let percent = Double(text.replacingOccurrences(of: ",", with: ".")), percent.isFinite, percent >= 0 else { return nil }
            return percent / 100
        }?.map { Row(pid: $0.pid, cores: $0.value) }
    }
    static func parseMemory(_ data: Data) -> [MemoryRow]? { table(data, column: "MEM", samples: 1, read: bytes)?.map { MemoryRow(pid: $0.pid, bytes: $0.value) } }

    /// "640K" or "1440M". A `+` or `-` can follow when it changed since the sample before.
    private static func bytes(_ text: Substring) -> Double? {
        let number = text.last.map { "+-".contains($0) } == true ? text.dropLast() : text
        let units: [Character: Double] = ["B": 1, "K": 1024, "M": 1_048_576, "G": 1_073_741_824, "T": 1_099_511_627_776]
        guard let unit = number.last.flatMap({ units[$0] }), let amount = UInt64(number.dropLast()) else { return nil }
        return Double(amount) * unit
    }
    /// The last sample. One line that can't be read, and the whole answer counts for nothing.
    private static func table(_ data: Data, column: Substring, samples: Int, read: (Substring) -> Double?) -> [(pid: pid_t, value: Double)]? {
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n").map { $0.split(separator: " ") }
        let starts = lines.indices.filter { lines[$0].first == "PID" }
        guard starts.count == samples, let last = starts.last, starts.allSatisfy({ lines[$0] == ["PID", column] }) else { return nil }
        var rows: [(pid: pid_t, value: Double)] = []
        for line in lines[(last + 1)...] where !line.isEmpty {
            guard line.count == 2, let pid = id(line[0]), let value = read(line[1]) else { return nil }
            rows.append((pid, value))
        }
        return rows.isEmpty ? nil : rows
    }
    /// The manual says that a sign for the kind of processor can follow.
    private static func id(_ text: Substring) -> pid_t? {
        let number = text.last.map { "+-*".contains($0) } == true ? text.dropLast() : text
        guard let id = pid_t(number), id >= 0 else { return nil }
        return id
    }
}

/// Adds up what the programs of one app use, so that Chrome is one line with one total.
struct AppSums: Sendable {
    /// `blocker` is `nil` when the program closed before it could be named.
    struct Sum { let blocker: Blocker?, service: HeatService?, amount: Double }
    let resolver: ProcessResolver

    func sums(_ rows: [(pid: pid_t, amount: Double)]) -> [Sum] {
        var left: [pid_t: Double] = [:]
        for row in rows where row.amount > 0 { left[row.pid, default: 0] += row.amount }
        let core = left.removeValue(forKey: 0)
        var found: [Sum] = []
        for b in blockers(left.keys.sorted()) {
            var amount = 0.0
            for p in b.processes { amount += left.removeValue(forKey: p.pid) ?? 0 }
            let service = b.processes.first.flatMap { HeatService(program: $0.executablePath) }
            // Spotlight and Photos run in several programs.
            if let i = found.firstIndex(where: { service != nil && $0.service == service }), let old = found[i].blocker {
                let both = Blocker(id: old.id, displayName: old.displayName, kind: old.kind, processes: old.processes + b.processes, evidence: [], quitTarget: nil, host: nil, bundlePath: old.bundlePath)
                found[i] = Sum(blocker: both, service: service, amount: found[i].amount + amount)
            } else { found.append(Sum(blocker: b, service: service, amount: amount)) }
        }
        // PID 0 is the core of macOS. It has no program to look up, and it never closes.
        if let core { found.append(Sum(blocker: Blocker(id: UUID(), displayName: "macOS", kind: .system, processes: [], evidence: [], quitTarget: nil, host: nil, bundlePath: nil), service: .core, amount: core)) }
        // Each for itself: together they could look like a big one.
        return found + left.values.map { Sum(blocker: nil, service: nil, amount: $0) }
    }

    /// Whether an app that was closed runs again, also when it rests for now. `shown` is who is listed now, and `since` is in seconds since 1970.
    func cameBack(_ old: Blocker?, shown: [Blocker], pids: [pid_t], since: UInt64) -> Blocker? {
        guard let old, let target = old.quitTarget else { return nil }
        if let bundle = old.bundlePath, let again = shown.first(where: { $0.bundlePath == bundle && $0.isInvisible == old.isInvisible && $0.quitTarget != nil }) { return again }
        guard let new = resolver.newCopy(of: target, among: pids, since: since) else { return nil }
        return blockers([new.pid]).first
    }
    private func blockers(_ pids: [pid_t]) -> [Blocker] { BlockerBuilder(resolver: resolver).blockers(from: pids.map { OpenFileProcess(pid: $0, command: "", user: "", files: []) }) }
}

extension Blocker {
    /// Only for apps. A tool that runs in a terminal can be someone's build, server or database.
    var quitTargetOfApp: ProcessIdentity? { kind == .app ? quitTarget : nil }
}
