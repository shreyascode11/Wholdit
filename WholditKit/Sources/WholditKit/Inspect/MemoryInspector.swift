import Darwin
import Foundation

/// Answers "is my memory full?" with what macOS itself says about it, and who has the most.
public struct MemoryInspector: Sendable {
    let runner: any CommandRunning
    let resolver: ProcessResolver
    let pressure: @Sendable () -> UInt32?
    let swap: @Sendable () -> UInt64?

    public init() { self.init(runner: CommandRunner(), resolver: ProcessResolver(), pressure: { Self.level() }, swap: { Self.swapInUse() }) }
    init(runner: any CommandRunning, resolver: ProcessResolver, pressure: @escaping @Sendable () -> UInt32?, swap: @escaping @Sendable () -> UInt64?) {
        self.runner = runner; self.resolver = resolver; self.pressure = pressure; self.swap = swap
    }

    /// Takes about half a second.
    public func look() async -> MemoryReport {
        let out = try? await runner.run(Top.tool, Top.memory, timeout: .seconds(5))
        let now = MemoryPressure(raw: pressure())
        guard let out, out.outcome == .exited(0), let rows = Top.parseMemory(out.stdout) else { return MemoryReport(now, swap: swap()) }
        let all = now.map { $0 > .normal } == true ? sums.sums(rows.map { ($0.pid, $0.bytes) }).map(use) : []
        return MemoryReport(now, all, swap: swap(), pids: rows.map(\.pid))
    }
    /// Only the pressure, without a list.
    func isFine() -> Bool { MemoryPressure(raw: pressure()) == .normal }

    func cameBack(_ old: MemoryUse, in report: MemoryReport, since: UInt64) -> MemoryUse? {
        guard old.quitTarget != nil, let again = sums.cameBack(old.blocker, shown: report.uses.compactMap(\.blocker), pids: report.pids, since: since) else { return nil }
        return report.uses.first { $0.blocker?.id == again.id } ?? use(AppSums.Sum(blocker: again, service: nil, amount: 0))
    }

    private var sums: AppSums { AppSums(resolver: resolver) }
    private func use(_ s: AppSums.Sum) -> MemoryUse { MemoryUse(id: s.blocker?.id ?? UUID(), blocker: s.blocker, service: s.service, bytes: s.amount) }

    // MARK: What macOS says

    private static func level() -> UInt32? {
        var value: UInt32 = 0, size = MemoryLayout<UInt32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &value, &size, nil, 0) == 0 && size == MemoryLayout<UInt32>.size ? value : nil
    }
    private static func swapInUse() -> UInt64? {
        var value = xsw_usage(), size = MemoryLayout<xsw_usage>.size
        return sysctlbyname("vm.swapusage", &value, &size, nil, 0) == 0 && size == MemoryLayout<xsw_usage>.size ? value.xsu_used : nil
    }
}
