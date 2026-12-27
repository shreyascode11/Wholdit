import Foundation
import Testing
@testable import WholditKit

@Suite struct LsofScannerTests {
    func interpret(_ outcome: CommandOutput.Outcome, _ out: Data, _ err: Data = Data()) -> ScanResult {
        LsofScanner.interpret(CommandOutput(outcome: outcome, stdout: out, stderr: err))
    }
    @Test func exitOneWithResultsIsUsed() throws {
        let r = interpret(.exited(1), try fixture("folder-deep-exit1.bin"))
        #expect(r.status == .finished); #expect(r.processes.count == 3)
    }
    @Test func exitOneAndSilentIsNothingVisible() {
        let r = interpret(.exited(1), Data()); #expect(r.status == .finished); #expect(r.processes.isEmpty)
    }
    @Test func exitOneWithErrorIsNotNothing() throws {
        let r = interpret(.exited(1), Data(), try fixture("missing-path.stderr.txt"))
        guard case .failed(let why) = r.status else { Issue.record("expected failed, got \(r.status)"); return }
        #expect(why.contains("No such file or directory"))
    }
    @Test func timeoutKeepsWhatWasFoundAndSaysSo() throws {
        let r = interpret(.timedOut, try fixture("volume-utf8.bin").prefix(300))
        #expect(r.status == .timedOut); #expect(!r.processes.isEmpty)
    }
    @Test func hostilePathStaysOneArgumentAfterTheSeparator() async {
        let seen = ArgumentsBox()
        let s = LsofScanner(runner: FakeRunner { exe, args in seen.set(exe.path, args); return CommandOutput(outcome: .exited(1), stdout: Data(), stderr: Data()) })
        _ = await s.file(URL(fileURLWithPath: "/tmp/$(rm -rf ~); -x\n.txt"))
        #expect(seen.value.0 == "/usr/sbin/lsof")
        #expect(seen.value.1.suffix(2) == ["--", "/tmp/$(rm -rf ~); -x\n.txt"])
    }
    @Test func netstatFindsPortsOfOtherUsers() throws {
        let rows = NetstatParser.listeners(try fixture("netstat-listeners.txt"))
        #expect(Set(rows.filter { $0.port == 5432 }.map(\.pid)) == [629])
        #expect(Set(rows.filter { $0.port == 63858 }.map(\.pid)) == [88183])
        #expect(Set(rows.map(\.port)) == [5432, 63858, 445])
    }
    /// macOS 15 has the number in a column of its own, without the name of the program.
    @Test func netstatOfMacOS15() throws {
        let rows = NetstatParser.listeners(try fixture("netstat-macos15.txt"))
        #expect(rows == [Listener(port: 22, pid: 1), Listener(port: 22, pid: 1)])
    }
}
final class ArgumentsBox: @unchecked Sendable {
    private let lock = NSLock(); private var v: (String, [String]) = ("", [])
    func set(_ a: String, _ b: [String]) { lock.withLock { v = (a, b) } }
    var value: (String, [String]) { lock.withLock { v } }
}
