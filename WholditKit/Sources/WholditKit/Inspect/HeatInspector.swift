import Darwin
import Foundation

/// Reads what `top -l 2 -s 5 -stats pid,cpu` prints. It comes with macOS and sees the programs of all users without admin rights.
enum Top {
    struct Row: Sendable, Hashable { let pid: pid_t, cores: Double }
    static let seconds: TimeInterval = 5
    static let tool = URL(fileURLWithPath: "/usr/bin/top")
    /// Never with `command`. Names are cut off, and a line break in one makes up a line for another program.
    static let arguments = ["-l", "2", "-s", "5", "-stats", "pid,cpu"]

    /// Only the second sample, because the first one says 0.0 for everything. `nil` when there aren't exactly two, or when anything in it can't be read.
    static func parse(_ data: Data) -> [Row]? {
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n").map { $0.split(separator: " ") }
        let starts = lines.indices.filter { lines[$0].first == "PID" }
        guard starts.count == 2, starts.allSatisfy({ lines[$0] == ["PID", "%CPU"] }) else { return nil }
        var rows: [Row] = []
        for line in lines[(starts[1] + 1)...] where !line.isEmpty {
            guard let row = row(line) else { return nil }
            rows.append(row)
        }
        return rows.isEmpty ? nil : rows
    }
    private static func row(_ parts: [Substring]) -> Row? {
        guard parts.count == 2 else { return nil }
        // The manual says that a sign for the kind of processor can follow.
        let number = parts[0].last.map { "+-*".contains($0) } == true ? parts[0].dropLast() : parts[0]
        guard let pid = pid_t(number), pid >= 0, let percent = Double(parts[1].replacingOccurrences(of: ",", with: ".")), percent.isFinite, percent >= 0 else { return nil }
        return Row(pid: pid, cores: percent / 100)
    }
}

/// How long all cores were busy since the Mac started. Public, and it needs no permission.
struct CPUTicks: Sendable, Hashable {
    let busy, all: UInt32

    static func now() -> CPUTicks? {
        var info = host_cpu_load_info(), count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) } }
        guard result == KERN_SUCCESS else { return nil }
        let (user, system, idle, nice) = info.cpu_ticks
        let busy = user &+ system &+ nice
        return CPUTicks(busy: busy, all: busy &+ idle)
    }
    /// The counters start again at zero after some weeks.
    static func share(from old: CPUTicks, to new: CPUTicks) -> Double? {
        let all = new.all &- old.all, busy = new.busy &- old.busy
        return all > 0 && busy <= all ? Double(busy) / Double(all) : nil
    }
}

/// Answers "why is my Mac hot or loud?" with what works the processor the most. It can't see the fans or the graphics chip, and never says so.
public struct HeatInspector: Sendable {
    let runner: any CommandRunning
    let resolver: ProcessResolver
    let processors: Int
    let ticks: @Sendable () -> CPUTicks?
    let warmth: @Sendable () -> HeatReport.Warmth
    /// Goes on while the Mac sleeps.
    let clock: @Sendable () -> TimeInterval

    public init() {
        self.init(runner: CommandRunner(), resolver: ProcessResolver(), processors: ProcessInfo.processInfo.processorCount, ticks: { CPUTicks.now() },
                  warmth: { [.serious, .critical].contains(ProcessInfo.processInfo.thermalState) ? .hot : .normal },
                  clock: { TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 })
    }
    init(runner: any CommandRunning, resolver: ProcessResolver, processors: Int, ticks: @escaping @Sendable () -> CPUTicks?, warmth: @escaping @Sendable () -> HeatReport.Warmth, clock: @escaping @Sendable () -> TimeInterval) {
        self.runner = runner; self.resolver = resolver; self.processors = max(1, processors); self.ticks = ticks; self.warmth = warmth; self.clock = clock
    }

    /// Takes five seconds, and a tenth of one core.
    public func look() async -> HeatReport {
        let start = clock(), before = ticks()
        let out = try? await runner.run(Top.tool, Top.arguments, timeout: .seconds(9))
        // When the Mac slept in between, the numbers are for all of that time.
        guard let out, out.outcome == .exited(0), clock() - start < Top.seconds + 3, let rows = Top.parse(out.stdout),
              let before, let after = ticks(), let busy = CPUTicks.share(from: before, to: after) else { return .failed }
        return HeatReport(uses(rows), busy: busy, seen: rows.reduce(0) { $0 + $1.cores }, processors: processors, warmth: warmth(), pids: rows.map(\.pid))
    }

    /// Whether something that was closed runs again, also when it rests for now. `since` is in seconds since 1970.
    func cameBack(_ old: HeatUse, in report: HeatReport, since: UInt64) -> HeatUse? {
        guard let target = old.quitTarget else { return nil }
        if let bundle = old.blocker?.bundlePath, let again = report.uses.first(where: { $0.blocker?.bundlePath == bundle && $0.blocker?.isInvisible == old.blocker?.isInvisible && $0.quitTarget != nil }) { return again }
        guard let new = resolver.newCopy(of: target, among: report.pids, since: since) else { return nil }
        return builder.blockers(from: [Self.row(new.pid)]).first.map { use($0, 0) }
    }

    private var builder: BlockerBuilder { BlockerBuilder(resolver: resolver) }
    private static func row(_ pid: pid_t) -> OpenFileProcess { OpenFileProcess(pid: pid, command: "", user: "", files: []) }
    private func use(_ blocker: Blocker?, _ cores: Double, _ service: HeatService? = nil) -> HeatUse { HeatUse(id: blocker?.id ?? UUID(), blocker: blocker, service: service, cores: cores, share: min(1, cores / Double(processors))) }

    private func uses(_ rows: [Top.Row]) -> [HeatUse] {
        var left: [pid_t: Double] = [:]
        for row in rows where row.cores > 0 { left[row.pid, default: 0] += row.cores }
        let core = left.removeValue(forKey: 0)
        var found: [HeatUse] = []
        for b in builder.blockers(from: left.keys.sorted().map(Self.row)) {
            var cores = 0.0
            for p in b.processes { cores += left.removeValue(forKey: p.pid) ?? 0 }
            let service = b.processes.first.flatMap { HeatService(program: $0.executablePath) }
            // Spotlight and Photos run in several programs.
            if let i = found.firstIndex(where: { service != nil && $0.service == service }), let old = found[i].blocker {
                let both = Blocker(id: old.id, displayName: old.displayName, kind: old.kind, processes: old.processes + b.processes, evidence: [], quitTarget: nil, host: nil, bundlePath: old.bundlePath)
                found[i] = use(both, found[i].cores + cores, service)
            } else { found.append(use(b, cores, service)) }
        }
        // PID 0 is the core of macOS. It has no program to look up, and it never closes.
        if let core { found.append(use(Blocker(id: UUID(), displayName: "macOS", kind: .system, processes: [], evidence: [], quitTarget: nil, host: nil, bundlePath: nil), core, .core)) }
        // Each for itself: together they could look like one that works hard.
        return found + left.values.map { use(nil, $0) }
    }
}
