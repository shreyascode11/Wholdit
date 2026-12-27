import Foundation

public struct Listener: Sendable, Hashable {
    public let port: UInt16
    /// `nil` when the row was there but its owner couldn't be read.
    public let pid: pid_t?
}

/// Reads `netstat -anv -p tcp`. Needed because lsof silently leaves out ports held by root and other users.
public enum NetstatParser {
    private static let owner = Pattern(#":([0-9]+)\s+[0-9a-f]{5}\s"#)
    /// macOS 15 prints the number alone, after four counters: "LISTEN 0 0 131072 131072 1 0 00180".
    private static let ownColumn = Pattern(#"LISTEN(?:\s+[0-9]+){4}\s+([0-9]+)\s+[0-9]+\s+[0-9a-f]{5}\s"#)
    public static func listeners(_ data: Data) -> [Listener] {
        String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { line in
            let columns = line.split(separator: " ")
            guard columns.count > 5, columns[0].hasPrefix("tcp"), columns[5] == "LISTEN",
                  let port = columns[3].split(separator: ".").last.flatMap({ UInt16($0) }) else { return nil }
            // "Code Helper (Plu:82884  00100": the name may contain spaces, so look for ":pid" before the hex state.
            let pid = (owner.first(in: line) ?? ownColumn.first(in: line)).flatMap { pid_t($0[1]) }
            return Listener(port: port, pid: pid)
        }
    }
}
