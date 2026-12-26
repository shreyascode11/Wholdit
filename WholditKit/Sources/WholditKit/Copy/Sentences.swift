import Foundation

/// Every sentence people read. Name the thing, say what it is doing, and claim only what was seen.
public enum Sentences {
    /// Safe to print: a file name can't add lines, hide text or reverse it.
    public static func clean(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { s in
            let hidden = s.properties.generalCategory == .control || (0x202A...0x202E).contains(s.value) || (0x2066...0x2069).contains(s.value)
            return hidden ? " " : s
        }))
    }
    static func fileName(_ path: String) -> String { "`\(clean(AppPath.baseName(path)))`" }

    public static func describe(_ finding: Finding) -> String {
        switch finding.reason {
        case .heldBy(let blocker): held(blocker)
        case .missing: "There's nothing at that location."
        case .locked(let count): count == 1 ? "This file is locked." : "\(count) items are locked."
        case .noPermission: "You don't have permission to change this."
        case .readOnlyVolume: "This drive is read-only."
        case .protectedBySystem: "macOS protects this."
        }
    }

    public static func held(_ b: Blocker) -> String {
        let name = clean(b.displayName)
        guard let first = b.evidence.first else { return "\(name) is using this." }
        let more = b.evidence.count > 1 ? " and \(b.evidence.count - 1) more" : ""
        switch first {
        case .listening(let port):
            return "Port \(port) is held by \(name)\(b.project.map { ", from `\(clean($0))`" } ?? "")."
        case .workingFolder(let path) where b.kind == .shell:
            return b.host.map { "A \(clean($0.name)) window is inside \(fileName(path))." } ?? "A command line (\(name)) is inside \(fileName(path))."
        case .workingFolder(let path): return "\(name) is working inside \(fileName(path))\(more)."
        case .runningFrom(let path): return "\(name) is running from here (\(fileName(path)))\(more)."
        case .openFile(let path): return "\(name) has \(fileName(path)) open\(more)."
        }
    }

    /// Said after the findings, or in place of them.
    public static func completeness(_ d: Diagnosis) -> String? {
        switch (d.completeness, d.findings.isEmpty) {
        case (.complete, false): nil
        case (.complete, true):
            if case .port(let port) = d.target { "Port \(port) is free." }
            else { "I can't see anything using this. macOS doesn't show me what it or other users have open." }
        case (.blockedButUnknown, _):
            if case .port(let port) = d.target { "Something is using port \(port), but macOS won't show me what." }
            else { "Something is using this, but macOS won't show me what." }
        case (.partial(let why), true): "I couldn't check this: \(clean(why))."
        case (.partial(let why), false): "I only checked part of it: \(clean(why))."
        }
    }

    // MARK: Drives

    public static let changedWhileLooking = "That changed while we were looking. Here is what I see now."
    public static let couldNotAsk = "I couldn't ask it to quit. Try closing it yourself."
    public static let onlyDrivesYet = "For now I can only help with drives. Drop the drive itself."
    public static func notEjectable(_ name: String) -> String { "\(clean(name)) is part of this Mac, so it can't be ejected." }
    public static func vanished(_ name: String) -> String { "\(clean(name)) was disconnected before macOS finished with it. Check your files the next time you plug it in." }
    public static func noAnswer(_ name: String) -> String { "macOS is still trying to eject \(clean(name)). Don't unplug it yet." }
    public static func ejectFailed(_ name: String, _ why: String) -> String { "\(clean(name)) couldn't be ejected. macOS says: \(clean(why))" }

    public static func completeness(_ p: DriveProblem) -> String? {
        switch p.completeness {
        case .complete: nil
        case .blockedButUnknown: "Something is using this drive, but macOS won't show me what. Close anything that may be using it, then try again."
        case .partial(let why): "There may be more. I only checked part of it: \(clean(why))."
        }
    }

    public static let notAPort = "A port is a number from 1 to 65535."
}
