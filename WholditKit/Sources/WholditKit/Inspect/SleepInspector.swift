import Foundation
import IOKit.pwr_mgt

protocol PowerReading: Sendable {
    /// `nil` when macOS gives no answer.
    func claims() -> [SleepClaim]?
    func neverSleeps() async -> Bool
}

/// Answers "what keeps this Mac awake?". Read-only.
public struct SleepInspector: Sendable {
    private let power: any PowerReading
    private let builder: BlockerBuilder
    private let now: @Sendable () -> Date

    public init() { self.init(power: SystemPower(), resolver: ProcessResolver(), now: { Date() }) }
    init(power: any PowerReading, resolver: ProcessResolver, now: @escaping @Sendable () -> Date) {
        self.power = power; builder = BlockerBuilder(resolver: resolver); self.now = now
    }

    public func look() async -> SleepReport {
        async let never = power.neverSleeps()
        guard let claims = power.claims() else { return await SleepReport(mine: [], system: [], neverSleeps: never, isReliable: false) }
        var pids: [pid_t] = []
        for claim in claims where !pids.contains(claim.pid) { pids.append(claim.pid) }
        let holders = builder.blockers(from: pids.map { OpenFileProcess(pid: $0, command: "", user: "", files: []) }).map { blocker in
            let own = claims.filter { c in blocker.processes.contains { $0.pid == c.pid } }
            return SleepHolder(blocker: blocker, keepsScreenOn: own.contains { $0.what == .screen }, usesSound: own.contains(where: \.usesSound),
                               age: own.compactMap(\.since).min().map { max(0, now().timeIntervalSince($0)) })
        }.sorted { ($0.age ?? 0) > ($1.age ?? 0) }
        return await SleepReport(mine: holders.filter { $0.blocker.kind != .system }, system: holders.filter { $0.blocker.kind == .system }, neverSleeps: never, isReliable: true)
    }
}

struct SystemPower: PowerReading {
    func claims() -> [SleepClaim]? {
        var answer: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&answer) == kIOReturnSuccess else { return nil }
        guard let raw = answer?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [] } // success without a list means nobody
        return Self.claims(in: Dictionary(uniqueKeysWithValues: raw.map { ($0.key.int32Value, $0.value) }))
    }

    static func claims(in raw: [pid_t: [[String: Any]]]) -> [SleepClaim] {
        raw.sorted { $0.key < $1.key }.flatMap { owner, items in
            items.compactMap { item -> SleepClaim? in
                guard (item[kIOPMAssertionLevelKey] as? Int ?? 0) != 0 else { return nil }
                let what: SleepClaim.What
                // The "true" type replaces older names for the same thing.
                switch item["AssertionTrueType"] as? String ?? item[kIOPMAssertionTypeKey] as? String {
                case "PreventUserIdleSystemSleep", "PreventSystemSleep", "NoIdleSleepAssertion": what = .mac
                case "PreventUserIdleDisplaySleep", "NoDisplaySleepAssertion": what = .screen
                default: return nil // for example that someone is using the Mac right now
                }
                let process = item["Process Name"] as? String
                if process == "powerd" { return nil } // it keeps the Mac on while the screen is on, always
                // Every app that opens gets this for its first two seconds.
                if process == "runningboardd", (item[kIOPMAssertionNameKey] as? String)?.hasSuffix(":FBApplicationProcess") == true { return nil }
                let behalf = (item["AssertionOnBehalfOfPID"] as? NSNumber)?.int32Value
                return SleepClaim(pid: behalf ?? owner, what: what, usesSound: process == "coreaudiod" && behalf != nil, since: item["AssertStartWhen"] as? Date)
            }
        }
    }

    func neverSleeps() async -> Bool {
        guard let out = try? await CommandRunner().run(URL(fileURLWithPath: "/usr/bin/pmset"), ["-g"], timeout: .seconds(3)) else { return false }
        return Self.neverSleeps(String(decoding: out.stdout, as: UTF8.self))
    }
    /// The line is ` sleep   1 (sleep prevented by …)`, in minutes. 0 means never.
    static func neverSleeps(_ settings: String) -> Bool {
        settings.split(separator: "\n").contains { line in
            let words = line.split(whereSeparator: \.isWhitespace)
            return words.count >= 2 && words[0] == "sleep" && words[1] == "0"
        }
    }
}
