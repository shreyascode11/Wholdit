import Foundation

public struct OpenFile: Sendable, Hashable {
    public enum Descriptor: Sendable, Hashable { case workingFolder, mapped, open(String) }
    public let descriptor: Descriptor
    /// `r`, `w` or `u` (both), when known.
    public let access: Character?
    public let name: String
}

public struct OpenFileProcess: Sendable, Hashable {
    public let pid: pid_t
    public var command: String
    public var user: String
    public var files: [OpenFile]
}

/// Reads `lsof -F0…`. Fields end with NUL and groups end with a newline.
/// File names are escaped by lsof even in this mode, so they are decoded here.
public enum LsofParser {
    public static func parse(_ data: Data) -> (processes: [OpenFileProcess], isTruncated: Bool) {
        var processes: [OpenFileProcess] = []
        var inProcess = false
        var file: (descriptor: OpenFile.Descriptor, access: Character?)?
        var chunks = data.split(separator: 0, omittingEmptySubsequences: false)
        // Whatever follows the last NUL is a lone newline, or a field that was cut off.
        let rest = chunks.popLast() ?? Data()
        let truncated = !(rest.isEmpty || rest.elementsEqual([10]))

        for var chunk in chunks {
            if chunk.first == 10 { chunk = chunk.dropFirst() }
            guard let key = chunk.first else { continue }
            let raw = chunk.dropFirst()
            if key == UInt8(ascii: "p") {
                file = nil
                let pid = pid_t(String(decoding: raw, as: UTF8.self))
                inProcess = pid != nil
                if let pid { processes.append(OpenFileProcess(pid: pid, command: "", user: "", files: [])) }
                continue
            }
            guard inProcess else { continue }
            let last = processes.count - 1
            switch key {
            case UInt8(ascii: "c"): processes[last].command = decode(raw)
            case UInt8(ascii: "L"): processes[last].user = decode(raw)
            case UInt8(ascii: "f"):
                switch String(decoding: raw, as: UTF8.self) {
                case "cwd": file = (.workingFolder, nil)
                case "txt", "mem": file = (.mapped, nil)
                case let other: file = (.open(other), nil)
                }
            case UInt8(ascii: "a"):
                if let c = raw.first, c != UInt8(ascii: " ") { file?.access = Character(UnicodeScalar(c)) }
            case UInt8(ascii: "n"):
                if let f = file { processes[last].files.append(OpenFile(descriptor: f.descriptor, access: f.access, name: decode(raw))) }
            default: break
            }
        }
        return (processes, truncated)
    }

    /// Undoes `\n`, `\t`, `\\` and `\xe0`. `^A` stays: lsof prints control bytes and the plain text the same way.
    static func decode(_ raw: Data) -> String {
        let bytes = Array(raw)
        var out: [UInt8] = [], i = 0
        while i < bytes.count {
            guard bytes[i] == UInt8(ascii: "\\"), i + 1 < bytes.count else { out.append(bytes[i]); i += 1; continue }
            let next = bytes[i + 1]
            if next == UInt8(ascii: "x"), i + 3 < bytes.count, let byte = UInt8(String(decoding: bytes[i + 2...i + 3], as: UTF8.self), radix: 16) {
                out.append(byte); i += 4; continue
            }
            let simple: [UInt8: UInt8] = [UInt8(ascii: "n"): 10, UInt8(ascii: "t"): 9, UInt8(ascii: "r"): 13, UInt8(ascii: "b"): 8, UInt8(ascii: "f"): 12, UInt8(ascii: "\\"): 92]
            if let byte = simple[next] { out.append(byte); i += 2 } else { out.append(bytes[i]); i += 1 }
        }
        return String(decoding: out, as: UTF8.self)
    }
}
