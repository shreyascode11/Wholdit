import Darwin
import Foundation
import Testing
@testable import WholditKit

struct FakeScanner: OpenFileScanning {
    var result = ScanResult(processes: [], status: .finished)
    var folder: String?
    func file(_ url: URL) async -> ScanResult { result }
    func folder(_ url: URL) async -> ScanResult { result }
    func volumes(_ mountPoints: [URL]) async -> ScanResult { result }
    func port(_ port: UInt16) async -> ScanResult { result }
    func workingFolder(of pid: pid_t) async -> String? { folder }
}
struct FakeProbe: PortProbing { let state: PortState; func state(of port: UInt16) -> PortState { state } }

@Suite struct PortTests {
    func ask(_ port: UInt16, scan: ScanResult = ScanResult(processes: [], status: .finished), netstat: Data = Data(), probe: PortState,
             processes: [ProcessSnapshot] = [], folder: String? = nil) async -> (Diagnosis, [String]) {
        let resolver = ProcessResolver(processes: FakeProcesses(processes), apps: FakeApps(), guard: ProcessGuard(userID: 501, ownPID: 999))
        let d = await OpenFileInspector(scanner: FakeScanner(result: scan, folder: folder),
                                        runner: FakeRunner { _, _ in CommandOutput(outcome: .exited(0), stdout: netstat, stderr: Data()) },
                                        resolver: resolver, probe: FakeProbe(state: probe)).inspect(port: port)
        return (d, d.findings.map(Sentences.describe) + [Sentences.completeness(d)].compactMap { $0 })
    }

    /// Seen for real: netstat printed nothing and reported success, and port 5432 was called free.
    @Test func silentToolsNeverMakeABusyPortFree() async {
        let (d, text) = await ask(5432, probe: .taken)
        #expect(d.completeness == .blockedButUnknown)
        #expect(text == ["Something is using port 5432, but macOS won't show me what."])
    }
    @Test func onlyTheProbeMakesAPortFree() async {
        #expect(await ask(5432, probe: .free).1 == ["Port 5432 is free."])
        #expect(await ask(5432, probe: .unsure).1.allSatisfy { !$0.contains("free") })
    }
    @Test func netstatNamesAnotherUsersProcessButItCantBeQuit() async throws {
        let (d, text) = await ask(5432, netstat: try fixture("netstat-listeners.txt"), probe: .taken, processes: [snap("/Library/PostgreSQL/18/bin/postgres", pid: 629, uid: 502)])
        #expect(text == ["Port 5432 is held by postgres."])
        guard case .explainOnly = d.findings[0].remedy else { Issue.record("offered \(d.findings[0].remedy)"); return }
    }
    @Test func ownerThatVanishedIsCheckedAgain() async {
        let scan = ScanResult(processes: [OpenFileProcess(pid: 77, command: "node", user: "user", files: [])], status: .finished)
        #expect(await ask(3000, scan: scan, probe: .taken).0.completeness == .blockedButUnknown)
        #expect(await ask(3000, scan: scan, probe: .free).1 == ["Port 3000 is free."])
    }
    @Test func serverIsNamedWithItsProject() async {
        let scan = ScanResult(processes: [OpenFileProcess(pid: 77, command: "node", user: "user", files: [])], status: .finished)
        let (_, text) = await ask(3000, scan: scan, probe: .taken, processes: [snap("/opt/homebrew/bin/node", pid: 77)], folder: "/Users/user/code/shop")
        #expect(text == ["Port 3000 is held by Node, from `shop`."])
    }
    @Test func hostileNamesCantAddLines() {
        #expect(Sentences.clean("a\nPort 1 is free.\u{202E}x") == "a Port 1 is free. x")
        #expect(Sentences.clean("नमस्ते 😀 👨‍👩‍👧") == "नमस्ते 😀 👨‍👩‍👧")
    }

    /// Real sockets on a port macOS picks. A listener must be seen every time, at once.
    /// "Free" may take a moment: a process that other tests start can briefly hold a copy of the socket.
    /// A port that stays "unsure" has someone else's live connection on it, so try another.
    @Test(arguments: [true, false]) func probeSeesARealListener(loopbackOnly: Bool) async throws {
        for _ in 0..<5 {
            let (s, port) = try listener(loopbackOnly: loopbackOnly)
            let during = PortProbe().state(of: port)
            close(s)
            #expect(during == .taken)
            for _ in 0..<50 {
                if PortProbe().state(of: port) == .free { return }
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        Issue.record("no port became free after its listener closed")
    }

    func listener(loopbackOnly: Bool) throws -> (Int32, UInt16) {
        let s = socket(AF_INET, SOCK_STREAM, 0)
        var a = sockaddr_in(); a.sin_len = 16; a.sin_family = UInt8(AF_INET); a.sin_addr.s_addr = loopbackOnly ? UInt32(0x7F00_0001).bigEndian : 0
        var n = socklen_t(16)
        let ok = withUnsafeMutablePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, 16) == 0 && listen(s, 1) == 0 && getsockname(s, $0, &n) == 0 } }
        try #require(ok)
        return (s, UInt16(bigEndian: a.sin_port))
    }
}
