import Darwin
import Foundation

public struct CommandOutput: Sendable {
    public enum Outcome: Sendable, Hashable { case exited(Int32), signalled(Int32), timedOut }
    public let outcome: Outcome
    public let stdout: Data
    public let stderr: Data
}

public enum CommandError: Error, Sendable, Hashable { case notAnAbsolutePath, couldNotLaunch(String) }

public protocol CommandRunning: Sendable {
    func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandOutput
}

/// Runs a tool directly, never through a shell. A timeout keeps the output so far; cancelling throws.
public struct CommandRunner: CommandRunning {
    /// Only tests replace this.
    private let signal: @Sendable (pid_t, Int32) -> Void
    public init() { self.init(signal: { _ = kill($0, $1) }) }
    init(signal: @escaping @Sendable (pid_t, Int32) -> Void) { self.signal = signal }

    public func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandOutput {
        guard executable.isFileURL, executable.path.hasPrefix("/") else { throw CommandError.notAnAbsolutePath }
        let child = Child(signal: signal)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { child.start(executable, arguments, timeout, $0) }
        } onCancel: {
            child.stop(.cancelled)
        }
    }
}

/// All state is touched only on `queue`.
private final class Child: @unchecked Sendable {
    enum Stop { case timedOut, cancelled }

    private let queue = DispatchQueue(label: "wholdit.command")
    private let process = Process()
    private var continuation: CheckedContinuation<CommandOutput, any Error>?
    private var output = [Data(), Data()]
    private var openPipes = 2
    private var exited = false
    private var stopped: Stop?
    private let signal: @Sendable (pid_t, Int32) -> Void
    init(signal: @escaping @Sendable (pid_t, Int32) -> Void) { self.signal = signal }

    func start(_ executable: URL, _ arguments: [String], _ timeout: Duration, _ continuation: CheckedContinuation<CommandOutput, any Error>) {
        queue.async { [self] in
            guard stopped == nil else { return continuation.resume(throwing: CancellationError()) }
            self.continuation = continuation
            process.executableURL = executable
            process.arguments = arguments
            // Without a UTF-8 locale, lsof prints Hindi and emoji as escapes.
            process.environment = ["LC_ALL": "en_US.UTF-8", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
            process.standardInput = FileHandle.nullDevice
            let pipes = [Pipe(), Pipe()]
            process.standardOutput = pipes[0]
            process.standardError = pipes[1]
            process.terminationHandler = { [self] _ in
                queue.async { [self] in
                    exited = true
                    finishIfDone()
                    // A grandchild can keep the pipe open after our child is gone. Don't wait for it.
                    queue.asyncAfter(deadline: .now() + 0.5) { [self] in finish() }
                }
            }
            do { try process.run() } catch {
                self.continuation = nil
                return continuation.resume(throwing: CommandError.couldNotLaunch(error.localizedDescription))
            }
            for (i, pipe) in pipes.enumerated() { read(pipe.fileHandleForReading, into: i) }
            let (seconds, atto) = timeout.components
            queue.asyncAfter(deadline: .now() + Double(seconds) + Double(atto) / 1e18) { [weak self] in self?.end(.timedOut) }
        }
    }

    func stop(_ reason: Stop) { queue.async { [self] in end(reason) } }

    /// Reads while the tool runs, so a full pipe can't block it.
    private func read(_ handle: FileHandle, into index: Int) {
        handle.readabilityHandler = { [self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            queue.async { [self] in
                if data.isEmpty { openPipes -= 1; finishIfDone() } else { output[index].append(data) }
            }
        }
    }

    private func end(_ reason: Stop) {
        guard stopped == nil, !exited else { return }
        stopped = reason
        guard process.isRunning else { return }
        signal(process.processIdentifier, SIGTERM)
        queue.asyncAfter(deadline: .now() + 0.3) { [self] in
            if !exited, process.isRunning { signal(process.processIdentifier, SIGKILL) }
            // A tool that waits for a broken drive doesn't even react to that. It ends when macOS lets go of it, without us.
            queue.asyncAfter(deadline: .now() + 0.7) { [self] in finish() }
        }
    }

    private func finishIfDone() { if exited, openPipes == 0 { finish() } }

    private func finish() {
        guard let continuation else { return }
        self.continuation = nil
        for case let pipe as Pipe in [process.standardOutput, process.standardError] { pipe.fileHandleForReading.readabilityHandler = nil }
        if stopped == .cancelled { return continuation.resume(throwing: CancellationError()) }
        guard exited else { return continuation.resume(returning: CommandOutput(outcome: .timedOut, stdout: output[0], stderr: output[1])) }
        let status = process.terminationStatus // raises an exception while the tool still runs
        let outcome: CommandOutput.Outcome = stopped == .timedOut ? .timedOut : process.terminationReason == .exit ? .exited(status) : .signalled(status)
        continuation.resume(returning: CommandOutput(outcome: outcome, stdout: output[0], stderr: output[1]))
    }
}
