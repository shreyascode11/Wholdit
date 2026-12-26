import Foundation
import Testing
@testable import WholditKit

@Suite struct CommandRunnerTests {
    let runner = CommandRunner()
    func exists(_ pid: pid_t) -> Bool { SystemProcesses().snapshot(of: pid) != nil }

    @Test func outputLargerThanThePipeDoesNotHang() async throws {
        let r = try await runner.run(URL(fileURLWithPath: "/bin/dd"), ["if=/dev/zero", "bs=1024", "count=2048"], timeout: .seconds(20))
        #expect(r.outcome == .exited(0)); #expect(r.stdout.count == 2048 * 1024); #expect(!r.stderr.isEmpty)
    }
    @Test func argumentsAreNotInterpreted() async throws {
        let r = try await runner.run(URL(fileURLWithPath: "/bin/echo"), ["$(whoami)", "; ls", "`id`"], timeout: .seconds(20))
        #expect(String(decoding: r.stdout, as: UTF8.self) == "$(whoami) ; ls `id`\n")
    }
    @Test func toolsRunWithUTF8() async throws {
        let r = try await runner.run(URL(fileURLWithPath: "/usr/bin/env"), [], timeout: .seconds(20))
        #expect(String(decoding: r.stdout, as: UTF8.self).contains("LC_ALL=en_US.UTF-8"))
    }
    @Test func timeoutEndsTheChildAndKeepsPartialOutput() async throws {
        // Prints its own PID, then hangs.
        let start = ContinuousClock.now
        let r = try await runner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "echo $$; exec sleep 60"], timeout: .milliseconds(700))
        #expect(r.outcome == .timedOut); #expect(ContinuousClock.now - start < .seconds(15))
        let pid = try #require(pid_t(String(decoding: r.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(!exists(pid))
    }
    @Test func childThatIgnoresTermIsStillEnded() async throws {
        let r = try await runner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "trap '' TERM; echo $$; while :; do sleep 1; done"], timeout: .milliseconds(700))
        #expect(r.outcome == .timedOut)
        let pid = try #require(pid_t(String(decoding: r.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(!exists(pid))
    }
    /// A failing drive or a server that is gone can hold a tool inside macOS, where not even SIGKILL reaches it.
    /// Here our signals are simply not sent, which looks the same from outside.
    @Test func aToolThatCannotBeEndedIsNotWaitedFor() async throws {
        let stubborn = CommandRunner(signal: { _, _ in }), start = ContinuousClock.now
        let r = try await stubborn.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "echo early; exec sleep 6"], timeout: .milliseconds(500))
        #expect(r.outcome == .timedOut); #expect(r.stdout == Data("early\n".utf8)); #expect(ContinuousClock.now - start < .seconds(4))
        let task = Task { try await stubborn.run(URL(fileURLWithPath: "/bin/sleep"), ["6"], timeout: .seconds(60)) }
        try await Task.sleep(for: .milliseconds(200)); task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(ContinuousClock.now - start < .seconds(5.5))
    }
    @Test func cancellingEndsTheChild() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("wholdit-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: file) }
        let task = Task { try await runner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "echo $$ > \"$0\"; exec sleep 60", file.path], timeout: .seconds(60)) }
        var pid: pid_t?
        for _ in 0..<200 where pid == nil {
            try await Task.sleep(for: .milliseconds(50))
            pid = (try? String(contentsOf: file, encoding: .utf8)).flatMap { pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        let child = try #require(pid)
        #expect(exists(child))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(!exists(child))
    }
    @Test func refusesRelativePathsAndMissingTools() async {
        await #expect(throws: CommandError.self) { try await runner.run(URL(string: "lsof")!, [], timeout: .seconds(1)) }
        await #expect(throws: CommandError.self) { try await runner.run(URL(fileURLWithPath: "/nope/tool"), [], timeout: .seconds(1)) }
    }
}
