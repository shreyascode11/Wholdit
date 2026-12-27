import Foundation

public enum OlderMac {
    /// Shows the simpler look of macOS 12 on any Mac: a debug build with `--snapshots <folder> --as-macos-12`.
    #if DEBUG
    public static let isPretended = CommandLine.arguments.contains("--as-macos-12")
    #else
    public static let isPretended = false
    #endif
    /// Before "System Preferences" became "System Settings", with other pages and links.
    public static let hasSystemPreferences: Bool = if #available(macOS 13, *) { isPretended } else { true }
}

// Swift has all of the following built in, but only from macOS 13 on. Wholdit runs on macOS 12, too.

/// How long something takes.
public struct Span: Sendable, Hashable, Comparable {
    public let seconds: Double
    public static func seconds(_ n: Double) -> Span { Span(seconds: n) }
    public static func milliseconds(_ n: Double) -> Span { Span(seconds: n / 1000) }
    public static let zero = Span(seconds: 0)
    public static func < (a: Span, b: Span) -> Bool { a.seconds < b.seconds }
    public static func + (a: Span, b: Span) -> Span { Span(seconds: a.seconds + b.seconds) }
    public static func - (a: Span, b: Span) -> Span { Span(seconds: a.seconds - b.seconds) }
    public static func * (a: Span, n: Double) -> Span { Span(seconds: a.seconds * n) }
}

/// A moment on a clock that never jumps, and that goes on while the Mac sleeps.
struct Moment: Sendable, Hashable, Comparable {
    private let nanoseconds: UInt64
    static var now: Moment { Moment(nanoseconds: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) }
    static func < (a: Moment, b: Moment) -> Bool { a.nanoseconds < b.nanoseconds }
    static func - (a: Moment, b: Moment) -> Span { Span(seconds: (Double(a.nanoseconds) - Double(b.nanoseconds)) / 1e9) }
    static func + (a: Moment, b: Span) -> Moment { Moment(nanoseconds: UInt64(max(0, Double(a.nanoseconds) + b.seconds * 1e9))) }
    static func - (a: Moment, b: Span) -> Moment { a + Span(seconds: -b.seconds) }
}

extension Task where Success == Never, Failure == Never {
    public static func sleep(for time: Span) async throws { try await sleep(nanoseconds: UInt64(max(0, time.seconds) * 1e9)) }
}

/// A value that only one thread at a time can touch.
final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(initialState: Value) { value = initialState }
    func withLock<Result>(_ body: (inout Value) throws -> Result) rethrows -> Result {
        lock.lock()
        defer { lock.unlock() }
        return try body(&value)
    }
}

/// Finds a pattern in a text.
struct Pattern: @unchecked Sendable { // an NSRegularExpression never changes, and may be used from any thread
    private let expression: NSRegularExpression
    /// Only for patterns that are written in the code. A wrong one stops the first test that uses it.
    init(_ pattern: String) { expression = try! NSRegularExpression(pattern: pattern) }

    /// The whole match, and then what stood in each pair of brackets.
    func first(in text: some StringProtocol) -> [String]? {
        let text = String(text)
        guard let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }
}
