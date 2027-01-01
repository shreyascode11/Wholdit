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
        case .openAsDisk(let name): "It's open as the disk “\(clean(name))”. Eject that disk first."
        case .missing: "There's nothing at that location."
        case .locked(let kind?, 0): "This \(name(kind)) is locked."
        case .locked(let kind?, let n): "This \(name(kind)) and \(things(n)) inside it are locked."
        case .locked(nil, let n): "\(things(n)) inside \(n == 1 ? "is" : "are") locked."
        case .lockedByOther(let n): "\(n == 1 ? "A lock" : "\(n) locks") here \(n == 1 ? "belongs" : "belong") to another user, so I can't remove \(n == 1 ? "it" : "them")."
        case .folderLocked(let folder): "The folder it's in, `\(clean(folder))`, is locked. That protects everything in it."
        case .noPermission(let folder): "You don't have permission to delete things from `\(clean(folder))`."
        case .noPermissionInside(let n): "You don't have permission to delete \(things(n)) inside."
        case .ownedByOther(let folder): "It belongs to another user, and only they can delete it from `\(clean(folder))`."
        case .accessRule(let kind): "An access rule on this \(name(kind)) blocks deleting it."
        case .notAllowed: "macOS won't let you delete this, and I can't tell why."
        case .readOnlyVolume: "This drive is read-only, so nothing on it can be deleted."
        case .protectedBySystem: "macOS protects this, so it can't be deleted."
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
        case .isRunning: return "\(name) is running."
        case .openFile(let path) where b.kind == .shell && b.host != nil: return "Something in a \(clean(b.host?.name ?? "")) window has \(fileName(path)) open\(more)."
        case .openFile(let path): return "\(name) has \(fileName(path)) open\(more)."
        }
    }

    /// The new fact for under a headline that already names the holder. `target` is the file in that headline.
    static func fact(_ b: Blocker, target: String? = nil) -> String {
        guard let first = b.evidence.first else { return "I can't see which file it has open." }
        let more = b.evidence.count > 1 ? " and \(b.evidence.count - 1) more" : ""
        switch first {
        case .openFile where b.kind == .shell, .workingFolder where b.kind == .shell: return held(b)
        case .openFile(let path) where AppPath.baseName(path) == target && b.evidence.count == 1: return "Once it has closed, try deleting the file again."
        case .openFile(let path): return "It has \(fileName(path))\(more) open."
        case .workingFolder(let path): return "It's working inside \(fileName(path))\(more)."
        case .runningFrom(let path): return "It's running from here (\(fileName(path)))\(more)."
        case .isRunning: return "An app can't be deleted while it's open."
        case .listening: return held(b)
        }
    }

    /// Said after the findings, or in place of them.
    public static func completeness(_ d: Diagnosis) -> String? {
        switch (d.completeness, d.findings.isEmpty) {
        case (.complete, false): nil
        case (.complete, true):
            "I can't see anything using this. I also can't see what macOS itself or other users have open."
        case (.blockedButUnknown, _): "Something is using this, but macOS won't show me what."
        case (.partial(let why), true): "I couldn't check this: \(clean(why))."
        case (.partial(let why), false): "I only checked part of it: \(clean(why))."
        }
    }

    // MARK: Drives

    public static let changedWhileLooking = "That changed while we were looking. Here is what I see now."
    public static let couldNotAsk = "I couldn't ask it to quit. Try closing it yourself."
    public static func notEjectable(_ v: Volume) -> String { "\(clean(v.name)) is \(v.isVisible ? "part of this Mac, so it can't be ejected" : "a hidden disk, so I leave it alone")." }
    public static func vanished(_ name: String) -> String { "\(clean(name)) was disconnected before macOS finished with it. Check your files the next time you plug it in." }
    public static func othersStillIn(_ name: String) -> String { "\(clean(name)) is out, but something else on the same disk is still connected. Don't unplug it yet." }
    /// `who` is the program that macOS named, if it named one.
    public static func stillHeld(_ name: String, by who: String?) -> String {
        let holder = who.map(clean) ?? "something"
        return "The files on \(clean(name)) are closed, but \(holder) is still using the drive itself. Don't unplug it yet. Close anything that works with drives, then eject it in Disk Utility."
    }
    public static func noAnswer(_ name: String) -> String { "macOS is still trying to eject \(clean(name)). Don't unplug it yet." }
    public static func ejectFailed(_ name: String, _ why: String) -> String { "\(clean(name)) couldn't be ejected. macOS says: \(clean(why))" }

    public static func completeness(_ p: DriveProblem) -> String? {
        switch p.completeness {
        case .complete: nil
        case .blockedButUnknown: "Something is using this drive, but macOS won't show me what. Close anything that may be using it, then try again."
        case .partial(let why): "There may be more. I only checked part of it: \(clean(why))."
        }
    }

    // MARK: Sleep

    static func sleepAgain(_ name: String) -> String { "\(clean(name)) closed, but it's back and keeps your Mac awake again. Something may have restarted it." }
    static func sensorAgain(_ u: SensorUse) -> String { "\(clean(u.blocker?.displayName ?? "")) closed, but it's back and uses your \(Labels.sensorNames(u.sensors)) again. Something may have restarted it." }
    static func sensorNotSure(_ u: SensorUse) -> String { "\(clean(u.blocker?.displayName ?? "")) closed, but I couldn't check if your \(Labels.sensorNames(u.sensors)) \(u.sensors.count == 1 ? "is" : "are") off." }
    static func shortcutsStillBlocked(_ name: String) -> String { "\(clean(name)) has closed, but your shortcuts are still blocked." }
    static func netAgain(_ name: String) -> String { "\(clean(name)) closed, but it's back and uses your internet again. Something may have restarted it." }
    static func heatAgain(_ name: String) -> String { "\(clean(name)) closed, but it's running again. Something may have restarted it." }
    static func memoryClosed(_ name: String, from old: MemoryPressure?, to new: MemoryPressure?) -> String {
        let closed = "\(clean(name)) has closed"
        guard let old, let new else { return "\(closed)." }
        return new < old ? "\(closed). That helped, but it isn't enough yet." : "\(closed), but that wasn't enough."
    }
    static func sleepNotSure(_ name: String) -> String { "\(clean(name)) closed, but I couldn't check whether your Mac can sleep now." }

    static func hiddenAgain(_ name: String) -> String { "\(clean(name)) closed, but a new one is already running. Something has started it again." }

    // MARK: Files

    static func name(_ kind: ItemKind) -> String {
        switch kind { case .file: "file"; case .folder: "folder"; case .app: "app"; case .shortcut: "shortcut" }
    }
    static func things(_ n: Int) -> String { n == 1 ? "1 thing" : "\(n.formatted(.number.locale(Locale(identifier: "en_US")))) things" }

    public static let oneAtATime = "I can look at one thing at a time. This is the first one."
    static func couldNotUnlock(_ n: Int) -> String { "I couldn't unlock \(things(n))." }
    public static func completeness(_ p: FileProblem) -> String? {
        guard case .partial(let why) = p.completeness else { return p.findings.isEmpty ? Labels.nothingFoundText(p.url) : nil }
        return p.findings.isEmpty ? "I didn't find a reason, but I only checked part of it: \(clean(why))." : "There may be more. I only checked part of it: \(clean(why))."
    }

    // MARK: Ports

    public static func describe(_ h: PortHolder, port: UInt16) -> String {
        if case .container = h.advice { return "A container is using port \(port). Stop it in \(Labels.containerApp(h))." }
        var text = "Port \(port) is held by \(clean(h.blocker.displayName))"
        if let project = h.blocker.project { text += ", from `\(clean(project))`" }
        if h.blocker.kind == .devTool || h.blocker.kind == .unknown, let age = h.age { text += ", running for \(duration(age))" }
        return text + "."
    }
    public static func completeness(_ r: PortReport) -> String? {
        guard r.holders.isEmpty else { return nil }
        return switch r.availability {
        case .free: free(r.port)
        case .taken: "Something is using port \(r.port), but macOS won't show me what."
        case .unsure: clearing(r.port)
        }
    }
    public static func free(_ port: UInt16) -> String { "Port \(port) is free." }
    public static func clearing(_ port: UInt16) -> String { "I don't see anything listening on port \(port), but old connections may still be closing. Give it a minute." }
    static func restarted(_ port: UInt16, by parent: String?) -> String {
        "Port \(port) was freed, but something restarted it." + (parent.map { " It was started by \(clean($0))." } ?? "")
    }
    static func taken(_ port: UInt16, by name: String) -> String { "Port \(port) was freed, but \(clean(name)) took it." }
    static func stillHeld(_ port: UInt16, closed name: String) -> String { "\(clean(name)) is closed, but something else still holds port \(port)." }

    /// Rounded down, so it never claims more than was seen.
    static func duration(_ seconds: TimeInterval) -> String {
        for (unit, size) in [("day", 86_400.0), ("hour", 3600), ("minute", 60)] where seconds >= size {
            let n = Int(seconds / size)
            return "\(n) \(unit)\(n == 1 ? "" : "s")"
        }
        return "less than a minute"
    }

    public static let notAPort = "A port is a number from 1 to 65535."
}
