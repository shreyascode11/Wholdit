import Foundation

/// Headlines, buttons and hints for the drive screen.
public enum Labels {
    public static let whatsStuck = "What's stuck?"
    public static let dropHint = "Drop a drive here, or pick one below."
    public static let drives = "Drives"
    public static let noDrives = "No drives connected. Plug one in and it will show up here."
    public static let eject = "Eject"
    public static let tryAgain = "Try again"
    public static let back = "Back"
    public static let cancel = "Cancel"
    public static let done = "Done"
    public static let details = "Details"
    public static let quitWholdit = "Quit Wholdit"
    public static let openPanel = "Wholdit. Drop a stuck drive here."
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
    public static func waiting(_ b: Blocker, _ stage: DriveState.WaitStage) -> String {
        stage == .asked ? "I'll eject the drive as soon as it closes." : "\(Sentences.clean(b.displayName)) may be asking you to save. Check its window."
    }
    public static func forceQuestion(_ b: Blocker) -> String { "Force quit \(Sentences.clean(b.displayName))? Unsaved changes will be lost." }
    public static func forceConfirm(_ b: Blocker) -> String { "Force quit \(Sentences.clean(b.displayName))" }

    public static let safe = "Safe to unplug"
    public static func out(_ names: [String]) -> String { "\(list(names)) \(names.count == 1 ? "is" : "are") out." }
    public static let couldNot = "That didn't work"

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
