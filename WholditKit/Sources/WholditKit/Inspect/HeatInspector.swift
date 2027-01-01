import Darwin
import Foundation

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
        return HeatReport(sums.sums(rows.map { ($0.pid, $0.cores) }).map(use), busy: busy, seen: rows.reduce(0) { $0 + $1.cores }, processors: processors, warmth: warmth(), pids: rows.map(\.pid))
    }

    /// Whether something that was closed runs again, also when it rests for now.
    func cameBack(_ old: HeatUse, in report: HeatReport, since: UInt64) -> HeatUse? {
        guard old.quitTarget != nil, let again = sums.cameBack(old.blocker, shown: report.uses.compactMap(\.blocker), pids: report.pids, since: since) else { return nil }
        return report.uses.first { $0.blocker?.id == again.id } ?? use(AppSums.Sum(blocker: again, service: nil, amount: 0))
    }

    private var sums: AppSums { AppSums(resolver: resolver) }
    private func use(_ s: AppSums.Sum) -> HeatUse { HeatUse(id: s.blocker?.id ?? UUID(), blocker: s.blocker, service: s.service, cores: s.amount, share: min(1, s.amount / Double(processors))) }
}
