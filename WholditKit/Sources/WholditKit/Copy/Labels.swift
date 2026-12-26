import Foundation

/// Headlines, buttons and hints.
public enum Labels {
    public static let whatsStuck = "What's stuck?"
    public static let dropHint = "Drop a drive, file or app here."
    public static let drives = "Drives"
    public static let noDrives = "No drives connected. Plug one in and it will show up here."
    public static let eject = "Eject"
    public static let tryAgain = "Try again"
    public static let back = "Back"
    public static let cancel = "Cancel"
    public static let done = "Done"
    public static let details = "Details"
    public static let shown = "Shown", hidden = "Hidden"
    public static let quitWholdit = "Quit Wholdit"
    public static let openPanel = "Wholdit. Drop something that is stuck here."
    public static let stopWaiting = "Stop waiting"
    public static let keepWaiting = "Keep waiting"
    public static let forceQuit = "Force quit…"
    public static let dropNow = "Drop it. I'll take a look."

    public static func ejectName(_ name: String) -> String { "Eject \(Sentences.clean(name))" }
    public static func alsoEjects(_ names: [String]) -> String { "Also ejects \(list(names))" }
    public static func confirm(_ volume: Volume, _ others: [String]) -> String {
        "\(Sentences.clean(volume.name)) shares a disk with \(list(others)). They all eject together."
    }
    public static let ejectAll = "Eject all of them"
    public static func ejecting(_ v: Volume) -> String { "Ejecting \(Sentences.clean(v.name))…" }
    public static let looking = "If something is holding it, I'll find out what."

    public static func headline(_ p: DriveProblem) -> String {
        let drive = Sentences.clean(p.stuckName)
        return switch p.blockers.count {
        case 0: "\(drive) won't eject"
        case 1: "\(Sentences.clean(p.blockers[0].displayName)) is holding \(drive)"
        case let n: "\(n) things are holding \(drive)"
        }
    }
    /// What this blocker is doing, and what to do if there is no button for it.
    public static func explain(_ b: Blocker) -> String {
        switch b.kind {
        case .system: "\(Sentences.clean(b.displayName)) is still busy with this drive. Wait a moment, then try again."
        case .shell: Sentences.held(b) + " Close it, or type `cd ~` there."
        default: Sentences.held(b) + (b.quitTarget == nil ? " Close it yourself, then try again." : "")
        }
    }
    /// The drive only ejects by itself when this was the last thing holding it.
    public static func quit(_ b: Blocker, isOnlyOne: Bool) -> String {
        "Quit \(Sentences.clean(b.displayName))" + (isOnlyOne ? " and eject" : "")
    }
    public static func show(_ name: String) -> String { "Show \(Sentences.clean(name))" }

    public static func waitingHeadline(_ b: Blocker) -> String { "Asked \(Sentences.clean(b.displayName)) to quit…" }
    public static func waiting(_ b: Blocker, _ stage: WaitStage) -> String {
        stage == .asked ? "I'll eject the drive as soon as it closes." : "\(Sentences.clean(b.displayName)) may be asking you to save. Check its window."
    }
    public static func forceQuestion(_ b: Blocker) -> String { "Force quit \(Sentences.clean(b.displayName))? Unsaved changes will be lost." }
    public static func forceConfirm(_ b: Blocker) -> String { "Force quit \(Sentences.clean(b.displayName))" }

    public static let safe = "Safe to unplug"
    public static func out(_ names: [String]) -> String { "\(list(names)) \(names.count == 1 ? "is" : "are") out." }
    public static let couldNot = "That didn't work"

    // MARK: Welcome and settings

    public static let welcome = "Hi, I'm Plunk"
    public static let welcomeText = "Drop something stuck in here, and I'll tell you what's holding it."
    public static let tryPractice = "Try it with a practice file"
    public static let skip = "Skip"
    public static let practiceName = "Practice file.txt"
    public static let practiceDone = "That's all there is to it. Now try something that's really stuck."
    public static let practiceFailed = "I couldn't make a practice file. Try it with a file of your own."

    public static let settings = "Settings"
    public static let openAtLogin = "Open Wholdit when I log in"
    public static let loginNeedsApproval = "macOS needs your OK for this, in System Settings under Login Items."
    public static let loginFailed = "macOS didn't allow that change."
    public static let popSound = "Play a soft pop when something comes free"
    public static func version(_ v: String) -> String { "Wholdit \(v)" }
    public static let about = "Free and open source. Wholdit never goes online, and nothing leaves your Mac."
    public static let sourceCode = "Source code on GitHub"
    public static let sourceURL = URL(string: "https://github.com/shreyascode11/Wholdit")!

    // MARK: Files

    public static let chooseFile = "Choose a file…"
    public static let choose = "Choose"
    public static let chooseHint = "Choose the file, folder or app that won't delete."
    public static let nothingFound = "I found nothing blocking it"
    public static let fileIsFree = "It's free"

    /// Short enough for a headline. The full name is in Finder.
    static func short(_ url: URL) -> String {
        let name = Sentences.clean(url.lastPathComponent)
        return name.count > 36 ? "\(name.prefix(20))…\(name.suffix(12))" : name
    }
    public static func checkingFile(_ url: URL) -> String { "Checking \(short(url))…" }
    public static func fileProgress(_ checked: Int?) -> String {
        checked.map { "Still looking. \(Sentences.things($0)) checked so far." } ?? "Looking for what's holding it…"
    }
    public static func nothingFoundText(_ url: URL) -> String { "Try deleting \(short(url)) again. I can't see what macOS itself or other users have open." }
    public static func tryDeleting(_ url: URL) -> String { Practice.isPractice(url) ? practiceDone : "Try deleting \(short(url)) now." }

    public static func headline(_ p: FileProblem) -> String {
        let name = short(p.url), holders = p.findings.compactMap(\.blocker)
        if case .missing? = p.findings.first?.reason { return "\(name) isn't there" }
        guard let first = holders.first, holders.count == p.findings.count else { 
            if !p.findings.isEmpty { return "Why “\(name)” won't delete" }
            return p.completeness == .complete ? nothingFound : "No answer for “\(name)” yet"
        }
        if holders.count == 1, first.evidence == [.isRunning] { return String(Sentences.held(first).dropLast()) }
        return holders.count == 1 ? "\(Sentences.clean(first.displayName)) is using \(name)" : "\(holders.count) things are using \(name)"
    }
    public static func explain(_ f: Finding) -> String {
        guard let b = f.blocker else { return Sentences.describe(f) }
        return switch b.kind {
        case .system: "\(Sentences.clean(b.displayName)) is busy with this. Wait a moment, then check again."
        case .shell: Sentences.held(b) + " Close it, or type `cd ~` there."
        default: Sentences.held(b) + (b.quitTarget == nil ? " Close it yourself, then check again." : "")
        }
    }
    public static func unlock(_ f: Finding, _ count: Int) -> String {
        if case .folderLocked(let folder) = f.reason { return "Unlock \(Sentences.clean(folder))" }
        return count == 1 ? "Unlock" : unlockAll(count) + "…"
    }
    public static func unlockAll(_ count: Int) -> String { "Unlock \(Sentences.things(count))" }
    public static func unlockQuestion(_ count: Int) -> String { unlockAll(count) + "?" }
    public static func unlockScope(_ url: URL) -> String { "This removes the locks in \(short(url)). Nothing is deleted." }
    public static func waitingForFile(_ b: Blocker, _ stage: WaitStage) -> String { stage == .asked ? "I'll look again as soon as it closes." : waiting(b, stage) }

    public static func announcement(_ s: FileState) -> String? {
        switch s {
        case .idle: nil
        case .inspecting(let url, _): checkingFile(url)
        case .found(let p): p.note ?? headline(p)
        case .confirmingUnlock(_, let items): unlockQuestion(items.count)
        case .waiting(_, let b, let stage): stage == .asked ? waitingHeadline(b) : waitingForFile(b, stage)
        case .clear: nothingFound
        case .free(let url): "\(fileIsFree). \(tryDeleting(url))"
        }
    }

    // MARK: Ports

    public static let ports = "Ports"
    public static let refresh = "Look again"
    public static let checkAnother = "Check another port"
    public static let portExample = "Number"
    public static let check = "Check"
    public static let lookingForPorts = "Looking for ports in use…"
    public static let noPorts = "None of your apps are using a port."
    public static let portsFailed = "I couldn't get the list of ports."
    public static let hiddenPorts = "macOS hides ports that belong to other users. Type a number to check one."
    public static let copyCommand = "Copy command"
    public static let copied = "Copied"
    public static let openSettings = "Open System Settings"
    public static let checkAgain = "Check again"
    public static let notSureYet = "Not sure yet"
    public static let edit = "Edit", cut = "Cut", copy = "Copy", paste = "Paste", selectAll = "Select All"

    public static func systemPorts(_ count: Int, isShown: Bool) -> String { isShown ? "Hide system ports" : "Show system ports (\(count))" }
    public static func checking(_ port: UInt16) -> String { "Checking port \(port)…" }
    public static func portRow(_ r: PortReport) -> String {
        guard let h = r.holders.first else { return "" }
        let more = r.holders.count > 1 ? " and \(r.holders.count - 1) more" : ""
        return Sentences.clean(h.blocker.project ?? h.blocker.displayName) + more
    }
    /// The tool, when the row already shows the project.
    public static func portRowDetail(_ r: PortReport) -> String? {
        r.holders.first.flatMap { $0.blocker.project == nil ? nil : Sentences.clean($0.blocker.displayName) }
    }
    /// Only offers to free what can be freed.
    public static func portRowButton(_ r: PortReport) -> String { r.holders.allSatisfy { $0.advice == .quit } ? "Free…" : details }
    public static func portRowSpoken(_ r: PortReport) -> String { "Port \(r.port), \(portRow(r)). \(portRowButton(r))" }
    public static func portHeadline(_ r: PortReport) -> String {
        r.holders.count > 1 ? "\(r.holders.count) things hold port \(r.port)" : "Port \(r.port) is in use"
    }
    /// "Free port 3000" is only promised when nothing else holds it, and never for an app, because the whole app closes.
    public static func free(_ h: PortHolder, port: UInt16, isOnlyOne: Bool) -> String {
        h.blocker.kind == .app || !isOnlyOne ? "Quit \(Sentences.clean(h.blocker.displayName))" : "Free port \(port)"
    }
    public static func explain(_ h: PortHolder) -> String? {
        switch h.advice {
        case .quit: h.blocker.kind == .app ? "To free the port, the whole app has to quit." : nil
        case .container: nil
        case .airPlay: "This is AirPlay Receiver. You can turn it off in System Settings, under AirDrop & Handoff."
        case .brewService: "Homebrew keeps this running and starts it again if it's closed. To stop it, run this in Terminal:"
        case .otherUser: "It belongs to another user, so I can't close it."
        case .system: "It's part of macOS, so I can't close it."
        case .closeYourself: "It runs in the background, so I can't quit it safely. Close whatever started it, then check again."
        }
    }
    public static func command(_ advice: PortAdvice) -> String? {
        if case .brewService(let name) = advice { "brew services stop \(name)" } else { nil }
    }
    static func containerApp(_ h: PortHolder) -> String {
        h.blocker.bundlePath.map { AppPath.appName($0) } ?? "Colima"
    }
    public static func waiting(_ h: PortHolder, _ stage: WaitStage) -> String {
        if stage == .asked { return "I'll check the port as soon as it closes." }
        let name = Sentences.clean(h.blocker.displayName)
        return h.blocker.kind == .app ? "\(name) may be asking you to save. Check its window." : "\(name) hasn't closed yet."
    }

    public static func announcement(_ s: PortState) -> String? {
        switch s {
        case .idle: nil
        case .checking(let port): checking(port)
        case .held(let r): r.note ?? r.holders.first.map { Sentences.describe($0, port: r.port) } ?? Sentences.completeness(r)
        case .waiting(_, let h, let stage): stage == .asked ? waitingHeadline(h.blocker) : waiting(h, stage)
        case .free(let port): Sentences.free(port)
        case .clearing(let port): Sentences.clearing(port)
        }
    }

    /// For AirPlay Receiver.
    public static let airPlaySettings = URL(string: "x-apple.systempreferences:com.apple.AirDrop-Handoff-Settings.extension")!

    static func list(_ names: [String]) -> String { names.map(Sentences.clean).formatted(.list(type: .and).locale(Locale(identifier: "en_US"))) }

    /// What VoiceOver says when the screen changes.
    public static func announcement(_ s: DriveState) -> String? {
        switch s {
        case .idle: nil
        case .confirming(let v, let o): confirm(v, o)
        case .inspecting(let v): ejecting(v)
        case .blocked(let p): headline(p)
        case .waiting(_, let b, let stage): stage == .asked ? waitingHeadline(b) : waiting(b, stage)
        case .done(let names): "\(safe). \(out(names))"
        case .failed(let why): why
        }
    }
}
