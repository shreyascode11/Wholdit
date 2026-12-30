import Darwin
import Foundation

/// Reads what `nettop -P -x -d -L 2 -J bytes_in,bytes_out` prints: `name.pid,down,up,`
enum Nettop {
    struct Row: Sendable, Hashable { let name: String, pid: pid_t, down, up: Double }
    static let seconds: TimeInterval = 5
    static let tool = URL(fileURLWithPath: "/usr/bin/nettop")
    /// `external` leaves out what stays inside this Mac. The home network can't be left out without reading addresses.
    /// With a VPN on, that's only the VPN's own app. The apps behind it are under `undefined`.
    static func arguments(hasVPN: Bool) -> [String] { ["-P", "-x", "-n", "-d", "-s", "5", "-L", "2", "-t", "external"] + (hasVPN ? ["-t", "undefined"] : []) + ["-J", "bytes_in,bytes_out"] }
    private static let header = ",bytes_in,bytes_out,"

    /// Only the second sample. The first one is everything since each program started. `nil` when there aren't two.
    static func parse(_ data: Data) -> [Row]? {
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n"), starts = lines.indices.filter { lines[$0] == header }
        guard starts.count == 2 else { return nil }
        return lines[(starts[1] + 1)...].compactMap(row)
    }
    /// From the right, because names aren't quoted and can have commas, dots, spaces and line breaks in them.
    private static func row(_ line: Substring) -> Row? {
        let parts = line.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count >= 4, parts.last == "", let up = UInt64(parts[parts.count - 2]), let down = UInt64(parts[parts.count - 3]) else { return nil }
        let who = parts.dropLast(3).joined(separator: ",")
        guard let dot = who.lastIndex(of: "."), let pid = pid_t(who[who.index(after: dot)...]), pid >= 0 else { return nil }
        return Row(name: String(who[..<dot]), pid: pid, down: Double(down), up: Double(up))
    }
}

/// Answers "who's using my internet?". Read-only, and never reads an address or the name of a website.
public struct NetInspector: Sendable {
    /// Bytes per second. Every Mac chats a little all the time.
    static let tiny: Double = 25_000
    static let most = 5

    let runner: any CommandRunning
    let resolver: ProcessResolver
    let hasVPN: @Sendable () -> Bool
    /// Goes on while the Mac sleeps.
    let clock: @Sendable () -> TimeInterval

    public init() { self.init(runner: CommandRunner(), resolver: ProcessResolver(), hasVPN: { VPN.isOn() }, clock: { TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }) }
    init(runner: any CommandRunning, resolver: ProcessResolver, hasVPN: @escaping @Sendable () -> Bool, clock: @escaping @Sendable () -> TimeInterval) { self.runner = runner; self.resolver = resolver; self.hasVPN = hasVPN; self.clock = clock }

    /// Takes five seconds, and more than one processor core. Only for when someone asks.
    public func look() async -> NetReport {
        let start = clock(), vpn = hasVPN()
        let out = try? await runner.run(Nettop.tool, Nettop.arguments(hasVPN: vpn), timeout: .seconds(9))
        // When the Mac slept in between, the numbers are for all of that time.
        guard let out, out.outcome == .exited(0), clock() - start < Nettop.seconds + 3, let rows = Nettop.parse(out.stdout) else { return NetReport(uses: [], isReliable: false, hasVPN: false) }
        return NetReport(uses: uses(rows.filter { $0.down + $0.up > 0 }), isReliable: true, hasVPN: vpn || hasVPN())
    }

    private func uses(_ rows: [Nettop.Row]) -> [NetUse] {
        // A loop, because older compilers give up on this as one expression.
        var speeds: [pid_t: (down: Double, up: Double)] = [:]
        for row in rows {
            let old = speeds[row.pid] ?? (0, 0)
            speeds[row.pid] = (old.down + row.down / Nettop.seconds, old.up + row.up / Nettop.seconds)
        }
        let core = speeds.removeValue(forKey: 0)
        let blockers = BlockerBuilder(resolver: resolver).blockers(from: speeds.keys.sorted().map { OpenFileProcess(pid: $0, command: "", user: "", files: []) })
        var found: [NetUse] = [], left = speeds
        for b in blockers {
            var down = 0.0, up = 0.0
            for p in b.processes { if let s = left.removeValue(forKey: p.pid) { down += s.down; up += s.up } }
            let service = b.processes.first.flatMap { NetService(program: $0.executablePath) }
            // iCloud and downloads run in several programs, some for the user and some for the whole Mac.
            if let i = found.firstIndex(where: { service != nil && $0.service == service }), let old = found[i].blocker {
                let both = Blocker(id: old.id, displayName: old.displayName, kind: old.kind, processes: old.processes + b.processes, evidence: [], quitTarget: nil, host: nil, bundlePath: old.bundlePath)
                found[i] = NetUse(id: old.id, blocker: both, service: service, down: found[i].down + down, up: found[i].up + up)
            } else { found.append(NetUse(id: b.id, blocker: b, service: service, down: down, up: up)) }
        }
        // PID 0 is the core of macOS. It has no program to look up, and it never closes.
        if let core { found.append(NetUse(id: UUID(), blocker: Blocker(id: UUID(), displayName: "macOS", kind: .system, processes: [], evidence: [], quitTarget: nil, host: nil, bundlePath: nil), service: .core, down: core.down, up: core.up)) }
        if !left.isEmpty { found.append(NetUse(id: UUID(), blocker: nil, service: nil, down: left.values.reduce(0) { $0 + $1.down }, up: left.values.reduce(0) { $0 + $1.up })) }
        return Array(found.filter { $0.total >= Self.tiny }.sorted { $0.total > $1.total }.prefix(Self.most))
    }
}

/// macOS always has a few tunnels of its own. Only one with a normal address belongs to a VPN.
enum VPN {
    static func isOn() -> Bool {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return false }
        defer { freeifaddrs(list) }
        return sequence(first: list, next: { $0?.pointee.ifa_next }).contains { item in
            guard let i = item?.pointee, let address = i.ifa_addr else { return false }
            return isTunnel(String(cString: i.ifa_name), family: address.pointee.sa_family, isUp: i.ifa_flags & UInt32(IFF_UP) != 0)
        }
    }
    static func isTunnel(_ name: String, family: sa_family_t, isUp: Bool) -> Bool {
        isUp && family == sa_family_t(AF_INET) && ["utun", "ipsec", "ppp", "tun", "tap"].contains(String(name.prefix { !$0.isNumber }))
    }
}
