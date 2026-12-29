import class AppKit.NSWorkspace
import Carbon.HIToolbox
import CoreGraphics
import Foundation

protocol SecureInputReading: Sendable {
    /// All of one moment. `session` is whom macOS names, and `front` the app in front.
    func next() -> (isOn: Bool, session: pid_t?, front: pid_t?)
    /// The same name from the I/O Registry, for when the session doesn't have it.
    func registryPID() async -> pid_t?
}

/// Only asks whether Secure Input is on. Wholdit never switches it, and never sees what is typed.
struct SecureInput: SecureInputReading {
    static let key = "kCGSSessionSecureInputPID"
    var runner: any CommandRunning = CommandRunner()

    func next() -> (isOn: Bool, session: pid_t?, front: pid_t?) {
        guard IsSecureEventInputEnabled() else { return (false, nil, nil) }
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return (true, Self.valid(session?[Self.key]), NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }
    func registryPID() async -> pid_t? {
        guard let out = try? await runner.run(URL(fileURLWithPath: "/usr/sbin/ioreg"), ["-a", "-w", "0", "-d", "1", "-k", "IOConsoleUsers"], timeout: .seconds(3)), out.outcome == .exited(0) else { return nil }
        return Self.pid(inRegistry: out.stdout, user: getuid())
    }

    /// Only from this user's own session. Somebody else can be logged in at the same time.
    static func pid(inRegistry data: Data, user: uid_t) -> pid_t? {
        let root = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
        let sessions = root?["IOConsoleUsers"] as? [[String: Any]] ?? []
        return sessions.first { ($0["kCGSSessionUserIDKey"] as? NSNumber)?.uint32Value == user }.flatMap { valid($0[key]) }
    }
    private static func valid(_ value: Any?) -> pid_t? { (value as? NSNumber)?.int32Value.nonZero }
}

private extension pid_t { var nonZero: pid_t? { self > 0 ? self : nil } }

/// Answers "why don't my shortcuts work?". Read-only.
public struct ShortcutInspector: Sendable {
    static let loginWindow = "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow"

    let input: any SecureInputReading
    let resolver: ProcessResolver
    let ownPID: pid_t
    let now: @Sendable () -> TimeInterval

    public init() { self.init(input: SecureInput(), resolver: ProcessResolver(), ownPID: getpid(), now: { ProcessInfo.processInfo.systemUptime }) }
    init(input: any SecureInputReading, resolver: ProcessResolver, ownPID: pid_t, now: @escaping @Sendable () -> TimeInterval) { self.input = input; self.resolver = resolver; self.ownPID = ownPID; self.now = now }

    func look() async -> SecureInputSample {
        let seen = input.next()
        guard seen.isOn else { return SecureInputSample(time: now(), isOn: false, holder: nil, front: .unknown) }
        var pid = seen.session
        if pid == nil { pid = await input.registryPID() }
        if pid == ownPID { pid = nil }
        let front: SecureInputSample.Front = if let front = seen.front { front == ownPID ? .wholdit : pid.map { isSameApp($0, front) } == true ? .holder : .other } else { .unknown }
        return SecureInputSample(time: now(), isOn: true, holder: pid.map(holder), front: front)
    }

    private func holder(_ pid: pid_t) -> SecureInputSample.Holder {
        let id = resolver.resolve(pid)?.identity
        return .init(pid: pid, startSeconds: id?.startSeconds ?? 0, startMicroseconds: id?.startMicroseconds ?? 0)
    }
    /// A helper that shows the password field of an app counts as that app.
    private func isSameApp(_ a: pid_t, _ b: pid_t) -> Bool {
        if a == b { return true }
        guard let one = resolver.resolve(a)?.bundlePath, let other = resolver.resolve(b)?.bundlePath else { return false }
        return one == other
    }

    func name(_ holder: SecureInputSample.Holder?) -> SecureHolder {
        guard let holder else { return .unnamed }
        guard let found = resolver.resolve(holder.pid), found.identity.startSeconds == holder.startSeconds, found.identity.startMicroseconds == holder.startMicroseconds else { return .gone }
        if found.identity.executablePath == Self.loginWindow { return .lockScreen }
        return BlockerBuilder(resolver: resolver).blockers(from: [OpenFileProcess(pid: holder.pid, command: "", user: "", files: [])]).first.map(SecureHolder.app) ?? .gone
    }

    /// For the command line: watches for as long as it takes to be sure. Without a window, Wholdit is never in front there.
    public func check() async -> ShortcutAnswer {
        var rule = SecureInputRule()
        let start = now()
        while true {
            let sample = await look()
            switch rule.add(sample) {
            case .off: return .free
            case .stuck(let holder): return .stuck(name(holder))
            case .inFront(let holder) where now() - start > SecureInputRule.longEnough: return .inFront(name(holder).blocker, stillOn: true)
            case .watching where now() - start > SecureInputRule.longEnough * 2: return .inFront(nil, stillOn: true)
            case .inFront, .watching: break
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
