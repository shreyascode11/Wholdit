import Foundation

/// "Memory…". Only what macOS says about it: no score, no share, and no promise that closing something makes the Mac fast.
extension Labels {
    public static let checkMemory = "Memory…"
    /// The Mac is still slow for somebody who came for that. Opens "Hot or Loud…", but that name would come from nowhere here.
    public static let slowAnyway = "Is your Mac slow? See what keeps it busy"

    public static func memoryName(_ u: MemoryUse) -> String { appName(u.blocker, u.service) }
    /// Counted like in Activity Monitor: 1 GB is 1024 MB.
    public static func memorySize(_ u: MemoryUse) -> String { memorySize(u.bytes) }
    private static func memorySize(_ bytes: Double) -> String {
        let mb = bytes / 1_048_576
        if mb >= 1000 { return String(format: "about %.1f GB", locale: Locale(identifier: "en_US_POSIX"), mb / 1024) }
        return mb < 10 ? "less than 10 MB" : "about \(Int((mb / 10).rounded()) * 10) MB"
    }
    public static func memoryRowDetail(_ u: MemoryUse) -> String { let size = memorySize(u); return size.prefix(1).uppercased() + size.dropFirst() }

    public static func memoryHeadline(_ s: MemoryState) -> String {
        switch s {
        case .idle, .measuring: return "Looking at your memory…"
        case .shown(let r, let picked?, _): return "\(memoryName(picked)) \(r.isOld ? "was" : "is") using \(memorySize(picked))"
        case .shown(let r, nil, _):
            switch r.pressure {
            case nil: return "macOS didn't give me an answer"
            case .normal?: return r.isOld ? "Your memory was fine" : "Your memory is fine"
            case .warning?: return r.isOld ? "Your memory was getting full" : "Your memory is getting full"
            case .critical?: return r.isOld ? "Your memory was full" : "Your memory is full"
            }
        case .waiting(_, _, let b, _): return waitingHeadline(b)
        case .released: return "Your memory is fine again"
        }
    }
    public static func memoryLine(_ s: MemoryState) -> String? {
        switch s {
        case .idle, .measuring(after: nil): return nil
        case .measuring(let use?): return "\(sleepReleasedHeadline(use.blocker?.displayName ?? "")). macOS can take a moment to notice."
        case .shown(_, let picked?, _): return memoryExplain(picked)
        case .shown(let r, nil, _): return memoryLine(r)
        case .waiting(_, _, let b, let stage): return stage == .asked ? "Then I'll check your memory again." : b.kind == .app ? waiting(b, stage) : "\(Sentences.clean(b.displayName)) hasn't closed yet."
        case .released(let name, _): return "\(sleepReleasedHeadline(name)), and macOS has enough memory to work with."
        }
    }
    private static func memoryLine(_ r: MemoryReport) -> String {
        switch r.pressure {
        case nil: return "So I can't tell whether your memory is full."
        case .normal?:
            let swap = Double(r.swap ?? 0), onDisk = swap >= 10 * 1_048_576 ? " It keeps \(memorySize(swap)) on your disk, as swap. That's normal." : ""
            return "macOS \(r.isOld ? "had" : "has") enough to work with.\(onDisk)"
        case .warning?, .critical?:
            let slow = r.pressure == .critical ? "That can slow your Mac down. " : ""
            if r.uses.isEmpty { return "\(slow)macOS didn't show me which apps use the most." }
            return "\(slow)These \(r.isOld ? "used" : "use") the most. Closing one that you don't need can help."
        }
    }
    private static func memoryExplain(_ u: MemoryUse) -> String {
        guard let b = u.blocker else { return "It closed before I could name it." }
        return u.service != nil ? "It's part of macOS, so I leave it alone." : leftAlone(b) ?? "That's for everything it has open. Quit it if you don't need it right now."
    }

    public static func announcement(_ s: MemoryState) -> String? {
        switch s {
        case .idle: return nil
        case .measuring: return memoryHeadline(s)
        case .waiting(_, _, let b, let stage): return stage == .asked ? waitingHeadline(b) : memoryLine(s)
        case .shown(var r, let picked, let note):
            r.isOld = false // not again when it has only become older
            let now = MemoryState.shown(r, picked, note: note)
            return [note, "\(memoryHeadline(now)).", memoryLine(now)].compactMap { $0 }.joined(separator: " ")
        case .released: return [memoryHeadline(s), memoryLine(s)].compactMap { $0 }.joined(separator: ". ")
        }
    }
}
