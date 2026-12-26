import Foundation

/// Headlines, buttons and hints.
public enum Labels {
    public static let whatsStuck = "What's stuck?"
    public static let dropHint = "Drop a drive, file or folder here"
    public static let drives = "Drives"
    public static let noDrives = "No drives connected."
    public static let eject = "Eject"
    public static let tryAgain = "Try again"
    public static let back = "Back"
    public static let cancel = "Cancel"
    public static let done = "Done"
    public static let details = "Details"
    public static let showDetails = "Show Details", hideDetails = "Hide Details"
    public static let more = "More"
    public static let shown = "Shown", hidden = "Hidden"
    public static let quitWholdit = "Quit Wholdit"
    public static let closeWindow = "Close"
    public static let openPanel = "Wholdit. Drop something that is stuck here."
    public static let stopWaiting = "Stop waiting"
    public static let keepWaiting = "Keep waiting"
    public static let forceQuit = "Force quit…"
    public static let dropNow = "Drop it. I'll take a look."

    public static func ejectName(_ name: String) -> String { "Eject \(Sentences.clean(name))" }
    public static func alsoEjects(_ names: [String]) -> String { "Also ejects \(list(names))" }
    public static func confirm(_ volume: Volume, _ others: [String]) -> String {
        others.isEmpty ? "If something is holding it, I'll tell you what." : "\(Sentences.clean(volume.name)) shares a disk with \(list(others)). They all eject together."
    }
    public static func confirmEject(_ others: [String]) -> String { others.isEmpty ? eject : "Eject all of them" }
    /// Also in project.yml, for Finder's menu.
    public static let service = "Check with Wholdit"
    public static func ejecting(_ v: Volume) -> String { "Ejecting \(Sentences.clean(v.name))…" }
    public static func scrollHint(_ count: Int) -> String { "Scroll to see all \(count)." }
    public static let looking = "If something is holding it, I'll find out what."

    public static func headline(_ p: DriveProblem) -> String {
        let drive = Sentences.clean(p.stuckName)
        return switch p.blockers.count {
        case 0: "\(drive) won't eject"
        case 1: "\(Sentences.clean(p.blockers[0].displayName)) is holding \(drive)"
        case let n: "\(n) things are holding \(drive)"
        }
    }
    /// Under the headline. With several blockers, the list says what each one does.
    public static func line(_ p: DriveProblem) -> String? {
        let parts = [p.blockers.count == 1 ? fact(p.blockers[0]) : nil, Sentences.completeness(p), p.others.isEmpty ? nil : "\(alsoEjects(p.others))."]
        return joined(parts)
    }
    private static func joined(_ parts: [String?]) -> String? {
        let said = parts.compactMap { $0 }
        return said.isEmpty ? nil : said.joined(separator: " ")
    }
    private static func fact(_ b: Blocker) -> String {
        switch b.kind {
        case .system where b.displayName == ProcessNames.securityCheck:
            "It's still checking an app from this drive. Wait a moment, then try again. If it doesn't finish, restarting your Mac releases the drive."
        case .system: "It's still busy with this drive. Wait a moment, then try again."
        case .shell: Sentences.held(b) + shellAdvice(b)
        default: Sentences.fact(b) + (b.quitTarget == nil ? " Close it yourself, then try again." : "")
        }
    }
    /// What this blocker is doing, and what to do if there is no button for it.
    public static func explain(_ b: Blocker) -> String {
        switch b.kind {
        case .system where b.displayName == ProcessNames.securityCheck:
            "macOS is still checking an app from this drive for safety. Wait a moment, then try again. If it doesn't finish, restarting your Mac releases the drive."
        case .system: "\(Sentences.clean(b.displayName)) is still busy with this drive. Wait a moment, then try again."
        case .shell: Sentences.held(b) + shellAdvice(b)
        default: Sentences.held(b) + (b.quitTarget == nil ? " Close it yourself, then try again." : "")
        }
    }
    /// `cd ~` only helps a window that is inside the folder.
    private static func shellAdvice(_ b: Blocker) -> String {
        let isInside = b.evidence.contains { if case .workingFolder = $0 { true } else { false } }
        return isInside ? " Close it, or type `cd ~` there." : " Wait until it's done, or close that window."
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
    public static func forceQuestion(_ b: Blocker) -> String { "\(forceHeadline(b)) \(forceWarning)" }
    public static func forceHeadline(_ b: Blocker) -> String { "Force quit \(Sentences.clean(b.displayName))?" }
    public static let forceWarning = "Unsaved changes will be lost."
    public static func forceConfirm(_ b: Blocker) -> String { "Force quit \(Sentences.clean(b.displayName))" }

    public static let safe = "Safe to unplug"
    public static func out(_ names: [String]) -> String { "\(list(names)) \(names.count == 1 ? "is" : "are") out." }
    public static let couldNot = "That didn't work"

    // MARK: Welcome and settings

    public static let welcome = "Hi, I'm Plunk"
    public static let welcomeText = "Drop something stuck in here, and I'll tell you what's holding it."
    public static let tryPractice = "Try it with a practice file"
    public static let skip = "Skip"
    public static let welcomeLogin = "So it can tell you who is holding a drive when Finder can't eject it."
    public static let practiceName = "Practice file.txt"
    public static let practiceDone = "That's all there is to it. Now try something that's really stuck."
    public static let practiceFailed = "I couldn't make a practice file. Try it with a file of your own."

    public static let settings = "Settings", settingsMenu = "Settings…"
    public static let openAtLogin = "Open Wholdit when I log in"
    public static let loginNeedsApproval = "macOS needs your OK for this, in System Settings under Login Items."
    public static let loginFailed = "macOS didn't allow that change."
    public static let windowSize = "Window size"
    public static let windowSizeHint = "Drag any edge or corner to change it."
    public static let normalSize = "Reset"
    public static let resetWindowSize = "Reset window size"
    public static let popSound = "Play a soft pop when something comes free"
    public static func version(_ v: String) -> String { "Wholdit \(v)" }
    public static let about = "Free and open source. Wholdit never goes online, and nothing leaves your Mac."
    public static let sourceCode = "Source code on GitHub"
    public static let sourceURL = URL(string: "https://github.com/shreyascode11/Wholdit")!

    // MARK: Sound

    public static let whoMadeSound = "Who made that sound?"
    public static let soundFailed = "I couldn't check this."
    public static func soundRemark(_ r: SoundReport) -> String? {
        if !r.isReliable { return soundFailed }
        if !r.makers.isEmpty { return nil }
        return r.coversEverything ? "No sound in the last 10 minutes." : "No sound since Wholdit opened."
    }
    public static func soundName(_ m: SoundMaker) -> String {
        if let b = m.blocker { return Sentences.clean(b.displayName) }
        return switch m.kind { case .notification: "A notification"; case .short: "A short sound"; case .player: "Something that has closed" }
    }
    /// "Using the speakers", because a program can keep them on while it's silent.
    public static func soundDetail(_ m: SoundMaker) -> String {
        if m.isPlaying, !m.tabs.isEmpty { return tabsPlaying(m.tabs) }
        if m.isPlaying { return "Using the speakers now" }
        let ago = m.age < 60 ? "just now" : "\(Sentences.duration(m.age)) ago"
        return switch (m.kind, m.blocker == nil) {
        case (.player, _): "Used the speakers \(ago)"
        case (.notification, false): "Notification, \(ago)"
        case (.short, false): "Short sound, \(ago)"
        case (_, true): "\(ago.prefix(1).uppercased() + ago.dropFirst()). macOS doesn't say whose"
        }
    }
    public static let showIt = "Show"
    public static let notificationSettings = "Settings…"
    public static func soundButtonSpoken(_ m: SoundMaker) -> String { m.notificationApp == nil ? "Show \(Sentences.clean(m.blocker?.host?.name ?? soundName(m)))" : "Notification settings for \(soundName(m))" }

    public static let stopSound = "Stop…"
    public static func stopSoundSpoken(_ m: SoundMaker) -> String { "\(soundName(m)). \(soundDetail(m)). Stop…" }

    // MARK: Sound from a browser tab

    private static func quoted(_ t: PlayingTab) -> String { t.title.isEmpty ? "A tab without a name" : "“\(Sentences.clean(t.title))”" }
    public static func tabTitle(_ t: PlayingTab) -> String { t.title.isEmpty ? "A tab without a name" : Sentences.clean(t.title) }
    public static func tabsPlaying(_ tabs: [PlayingTab]) -> String { tabs.count == 1 ? "\(quoted(tabs[0])) is playing" : "\(tabs.count) tabs are playing" }
    public static let lookingForTab = "Looking for the tab…"
    public static let tabPermissionHeadline = "Which tab is it?"
    public static func tabPermission(_ m: SoundMaker) -> String {
        "To see and stop a single tab in \(soundName(m)), Wholdit needs the Accessibility permission. macOS says that it lets an app control your Mac. Wholdit uses it only to read tab names, press the buttons on a tab, and press play/pause."
    }
    public static let givePermission = "Give permission…"
    public static let permissionHint = "Switch on Wholdit in the list, then come back. This window notices it by itself."
    public static func browserHeadline(_ m: SoundMaker) -> String { "\(soundName(m)) is using the speakers" }
    public static func inBrowser(_ m: SoundMaker) -> String { "In \(soundName(m))." }
    public static let noTabFound = "I can't see which tab it is. It may be a call, a small floating video, a window on another desktop, or one of so many tabs that it doesn't fit in the window."
    public static let pauseTab = "Pause"
    public static let muteTab = "Mute tab"
    public static let mute = "Mute"
    public static let closeTab = "Close tab"
    public static let closeIt = "Close"
    public static let showTab = "Show tab"
    public static func quitBrowser(_ m: SoundMaker) -> String { "Quit \(soundName(m))" }
    public static func tabIn(_ m: SoundMaker) -> String { "A tab in \(soundName(m))" }
    public static func tabButtonSpoken(_ button: String, _ t: PlayingTab) -> String { "\(button) \(tabTitle(t))" }
    public static let severalTabs = "I can pause a tab only when it plays alone. First stop the ones you don't want."
    public static func working(_ a: TabAction) -> String { switch a { case .pause: "Pausing…"; case .mute: "Muting…"; case .close: "Closing the tab…" } }
    public static func stopped(_ s: SoundStopped) -> String {
        switch s { case .paused: "Paused"; case .muted, .mutedInstead: "Muted"; case .closed: "Tab closed"; case .quit(let name): "\(Sentences.clean(name)) has closed" }
    }
    public static func stoppedText(_ s: SoundStopped) -> String? {
        switch s {
        case .paused(let t): "\(quoted(t)) is quiet now."
        case .muted(let t): "\(quoted(t)) is still running, without sound."
        case .mutedInstead(let t): "\(quoted(t)) can't be paused from outside, so I muted it instead."
        case .closed(let t): "\(quoted(t)) is gone. Shift-Command-T in the browser brings it back."
        case .quit: nil
        }
    }
    static func couldNotStop(_ t: PlayingTab, _ a: TabAction) -> String {
        a == .pause ? "\(quoted(t)) can't be paused from outside. It is still playing." : a == .close ? "\(quoted(t)) is still open. The page may be asking if you want to leave." : "That didn't work. \(quoted(t)) is still playing."
    }
    public static func waitingForBrowser(_ b: Blocker, _ stage: WaitStage) -> String { stage == .asked ? "All its tabs close with it." : waiting(b, stage) }
    public static func announcement(_ s: SoundState) -> String? {
        switch s {
        case .idle: nil
        case .needsPermission: tabPermissionHeadline
        case .looking: lookingForTab
        case .tabs(let m, let note): note ?? (m.tabs.isEmpty ? "\(browserHeadline(m)). \(noTabFound)" : tabsPlaying(m.tabs))
        case .working(_, let action): working(action)
        case .waiting(let b, let stage): stage == .asked ? waitingHeadline(b) : waitingForBrowser(b, stage)
        case .stopped(let s): [stopped(s), stoppedText(s)].compactMap { $0 }.joined(separator: ". ")
        }
    }

    // MARK: Coming to the front

    public static let whoJumped = "What jumped to the front?"
    private static func times(_ n: Int) -> String { n == 2 ? "twice" : "\(n) times" }
    private static func ago(_ j: FocusJump) -> String { j.age < 60 ? "just now" : "\(Sentences.duration(j.age)) ago" }
    public static func focusRowDetail(_ j: FocusJump) -> String {
        j.count == 1 ? "\(j.whileTyping ? "While you were typing" : "By itself"), \(ago(j))" : "\(times(j.count).prefix(1).uppercased() + times(j.count).dropFirst()), \(j.age < 60 ? "" : "last ")\(ago(j))"
    }
    public static func focusRowButton(_ j: FocusJump) -> String { j.quitTarget == nil ? details : "Quit…" }
    public static func focusRowSpoken(_ j: FocusJump) -> String { "\(Sentences.clean(j.blocker.displayName)). \(focusRowDetail(j)). \(focusRowButton(j))" }
    public static func focusHeadline(_ j: FocusJump) -> String { "\(Sentences.clean(j.blocker.displayName)) jumped to the front" }
    /// Only what was seen. Another app may have opened it, and macOS doesn't say so.
    public static func focusExplain(_ j: FocusJump) -> String {
        let what = j.whileTyping ? "You were typing when it came forward, and you hadn't clicked anything." : "You hadn't clicked or typed anything just before."
        let often = j.count > 1 ? " It did this \(times(j.count)) in the last hour." : ""
        let fix = j.hasClosed ? "It has closed since then."
            : j.blocker.kind == .system ? "It's part of macOS, so it probably has a question or a message for you. Look for its window."
            : j.blocker.quitTarget == nil ? "I can't quit it safely, so close it yourself."
            : j.count > 1 ? "If that bothers you, you can quit it." : "Once is normal, for example when it has something to ask. If it keeps doing it, you can quit it."
        return what + often + " " + fix
    }
    public static func quitJumper(_ j: FocusJump) -> String { "Quit \(Sentences.clean(j.blocker.displayName))" }
    public static func waitingForJumper(_ b: Blocker, _ stage: WaitStage) -> String { stage == .asked ? "It should close in a moment." : b.kind == .app ? waiting(b, stage) : "\(Sentences.clean(b.displayName)) hasn't closed yet." }
    public static let jumperClosed = "If it opens again and jumps forward, I'll list it again."
    public static func announcement(_ s: FocusState) -> String? {
        switch s {
        case .idle: nil
        case .shown(let j, let note): note ?? focusHeadline(j)
        case .waiting(let j, let stage): stage == .asked ? waitingHeadline(j.blocker) : waitingForJumper(j.blocker, stage)
        case .closed(let name): "\(sleepReleasedHeadline(name)). \(jumperClosed)"
        }
    }

    // MARK: Sleep

    public static let keepsAwake = "Keeping your Mac awake"
    public static let lookingForSleep = "Looking…"
    public static let nobodyKeepsAwake = "Nothing. It can sleep when you stop using it."
    public static let neverSleeps = "Your Mac is set to never sleep by itself. You can change that in System Settings, under Battery or Energy."
    public static let sleepFailed = "I couldn't check this."
    public static let canSleepNow = "Your Mac can sleep again."
    public static let checkingSleep = "Checking if your Mac can sleep…"

    private static func ago(_ h: SleepHolder) -> String? { h.age.map(Sentences.duration) }
    public static func sleepRowDetail(_ h: SleepHolder) -> String {
        [ago(h).map { "For \($0)" }, h.usesSound ? "using sound" : nil, h.keepsScreenOn ? "screen too" : nil].compactMap { $0 }.joined(separator: ", ")
    }
    public static func sleepRowButton(_ h: SleepHolder) -> String { h.blocker.quitTarget == nil ? details : h.blocker.kind == .app ? "Quit…" : "Stop…" }
    public static func sleepRowSpoken(_ h: SleepHolder) -> String { "\(Sentences.clean(h.blocker.displayName)). \(sleepRowDetail(h)). \(sleepRowButton(h))" }
    /// Under the list, or in place of it.
    public static func sleepRemark(_ r: SleepReport) -> String? {
        if !r.isReliable { return sleepFailed }
        if r.neverSleeps { return neverSleeps }
        guard r.mine.isEmpty else { return nil }
        return r.system.isEmpty ? nobodyKeepsAwake : "Only macOS itself: \(list(r.system.map(\.blocker.displayName))). That usually passes."
    }
    public static func sleepHeadline(_ h: SleepHolder) -> String { "\(Sentences.clean(h.blocker.displayName)) is keeping your Mac awake" }
    public static func sleepExplain(_ h: SleepHolder) -> String {
        let since = ago(h).map { "It has kept your Mac awake for \($0)" + (h.keepsScreenOn ? ", and the screen on too." : ".") }
        let why = if h.usesSound { "It's using sound, so this should end when the sound does." }
            else if h.blocker.displayName == "caffeinate" { "It's a small tool that keeps a Mac awake on purpose" + (h.blocker.host.map { ", started from \(Sentences.clean($0.name))." } ?? ".") }
            else { "That's normal while it plays, downloads or shares something. If it isn't doing that, you can quit it." }
        return [since, why, h.blocker.quitTarget == nil ? "I can't quit it safely, so close it yourself." : nil].compactMap { $0 }.joined(separator: " ")
    }
    public static func sleepQuit(_ h: SleepHolder) -> String { (h.blocker.kind == .app ? "Quit " : "Stop ") + Sentences.clean(h.blocker.displayName) }
    public static func waitingForSleep(_ b: Blocker, _ stage: WaitStage) -> String {
        stage == .asked ? "Then I'll check if your Mac can sleep." : b.kind == .app ? waiting(b, stage) : "\(Sentences.clean(b.displayName)) hasn't closed yet."
    }
    public static func sleepReleasedHeadline(_ name: String) -> String { "\(Sentences.clean(name)) has closed" }
    /// Only promises sleep when nothing at all is left.
    public static func sleepReleased(_ left: SleepReport) -> String {
        if !left.mine.isEmpty { return "\(list(left.mine.map(\.blocker.displayName))) \(left.mine.count == 1 ? "is" : "are") still keeping your Mac awake." }
        return left.canSleep ? canSleepNow : sleepRemark(left) ?? sleepFailed
    }
    public static func announcement(_ s: SleepState) -> String? {
        switch s {
        case .idle: nil
        case .held(let h, let note): note ?? sleepHeadline(h)
        case .waiting(let h, let stage): stage == .asked ? waitingHeadline(h.blocker) : waitingForSleep(h.blocker, stage)
        case .checking: checkingSleep
        case .released(let name, let left): "\(sleepReleasedHeadline(name)). \(sleepReleased(left))"
        }
    }

    // MARK: Files

    public static let chooseFile = "Choose…"
    public static let choose = "Choose"
    public static let chooseHint = "Choose the file, folder or app that won't delete."
    public static let nothingFound = "I found nothing blocking it"
    public static let fileIsFree = "It's free"

    /// Short enough for a headline. The full name is in Finder.
    static func short(_ url: URL) -> String {
        if Trash.isTrash(url) { return "the \(Trash.name)" }
        let name = Sentences.clean(url.lastPathComponent)
        return name.count > 36 ? "\(name.prefix(20))…\(name.suffix(12))" : name
    }
    public static func checkingFile(_ url: URL) -> String { "Checking \(short(url))…" }
    public static func fileProgress(_ checked: Int?) -> String {
        checked.map { "Still looking. \(Sentences.things($0)) checked so far." } ?? "Looking for what's holding it…"
    }
    public static let checkTrash = "Check the \(Trash.name)"
    public static let openTrash = "Open the \(Trash.name)"
    public static func nothingFoundHeadline(_ url: URL) -> String { Trash.isTrash(url) ? "Nothing in the \(Trash.name) is open" : nothingFound }
    public static let trashIsClosed = "Try emptying it now. If it still fails, open the \(Trash.name) and drag the item that won't go onto this window. macOS doesn't let me look inside by myself."
    public static func nothingFoundText(_ url: URL) -> String { Trash.isTrash(url) ? trashIsClosed : "Try deleting \(short(url)) again. I can't see what macOS itself or other users have open." }
    public static func tryDeleting(_ url: URL) -> String { Practice.isPractice(url) ? practiceDone : Trash.isTrash(url) || Trash.contains(url.path) ? "Try emptying the \(Trash.name) now." : "Try deleting \(short(url)) now." }

    public static func headline(_ p: FileProblem) -> String {
        let name = short(p.url), holders = p.findings.compactMap(\.blocker)
        if case .missing? = p.findings.first?.reason { return "\(name) isn't there" }
        guard let first = holders.first, holders.count == p.findings.count else {
            if p.findings.count == 1, case .locked(_?, 0) = p.findings[0].reason { return "“\(name)” is locked" }
            if !p.findings.isEmpty { return "“\(name)” won't delete" }
            return p.completeness == .complete ? nothingFoundHeadline(p.url) : Trash.isTrash(p.url) ? "No answer for the \(Trash.name) yet" : "No answer for “\(name)” yet"
        }
        if holders.count == 1, first.evidence == [.isRunning] { return String(Sentences.held(first).dropLast()) }
        if Trash.isTrash(p.url), holders.count == 1 { return "\(Sentences.clean(first.displayName)) is using something in the \(Trash.name)" }
        return holders.count == 1 ? "\(Sentences.clean(first.displayName)) is using \(name)" : "\(holders.count) things are using \(name)"
    }
    /// Under the headline. With several reasons, the list says them all.
    public static func line(_ p: FileProblem) -> String? {
        guard p.findings.count == 1 else { return Sentences.completeness(p) }
        return joined([fact(p.findings[0], p.url), Sentences.completeness(p)])
    }
    private static func fact(_ f: Finding, _ url: URL) -> String {
        guard let b = f.blocker else {
            return switch f.reason {
            case .locked(let kind?, 0): "A locked \(Sentences.name(kind)) can't be deleted."
            case .missing: "It may have been moved or deleted already."
            default: Sentences.describe(f)
            }
        }
        return switch b.kind {
        case .system: "It's busy with this. Wait a moment, then check again."
        case .shell: Sentences.held(b) + shellAdvice(b)
        default: Sentences.fact(b, target: url.lastPathComponent) + (b.quitTarget == nil ? " Close it yourself, then check again." : "")
        }
    }
    public static func explain(_ f: Finding) -> String {
        guard let b = f.blocker else { return Sentences.describe(f) }
        return switch b.kind {
        case .system: "\(Sentences.clean(b.displayName)) is busy with this. Wait a moment, then check again."
        case .shell: Sentences.held(b) + shellAdvice(b)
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
        case .clear(let url): nothingFoundHeadline(url)
        case .free(let url): "\(fileIsFree). \(tryDeleting(url))"
        }
    }

    // MARK: Ports

    public static let ports = "Ports"
    public static func portsSummary(_ list: PortList?) -> String {
        guard let list else { return "For developers" }
        return "For developers. " + (list.isReliable ? "\(list.mine.count) in use" : "Couldn't check")
    }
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
        guard r.holders.count <= 1 else { return "\(r.holders.count) things are using port \(r.port)" }
        guard let h = r.holders.first else { return "Port \(r.port) is in use" }
        if case .container = h.advice { return "A container is using port \(r.port)" }
        return "\(Sentences.clean(h.blocker.displayName)) is using port \(r.port)"
    }
    /// Under the headline: where it comes from, how long it has been running, and what to know before pressing the button.
    public static func line(_ r: PortReport) -> String? {
        guard r.holders.count <= 1 else { return nil }
        guard let h = r.holders.first else { return r.availability == .taken ? "macOS won't show me what is using it." : Sentences.completeness(r) }
        if case .container = h.advice { return "Stop it in \(containerApp(h))." }
        let age = h.blocker.kind == .devTool || h.blocker.kind == .unknown ? h.age.map { "running for \(Sentences.duration($0))" } : nil
        let facts = [h.blocker.project.map { "from `\(Sentences.clean($0))`" }, age].compactMap { $0 }.joined(separator: ", ")
        return joined([facts.isEmpty ? nil : facts.prefix(1).uppercased() + facts.dropFirst() + ".", explain(h)])
    }
    public static func portFree(_ port: UInt16) -> String { "Port \(port) is free" }
    public static let portReady = "You can use it now."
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
        if let app = h.blocker.bundlePath { return AppPath.appName(app) }
        let path = h.blocker.processes.first?.executablePath.lowercased() ?? ""
        return switch AppPath.baseName(path) {
        case "colima": "Colima"
        case "limactl", "ssh": "Colima or Lima" // of ssh, only their own tunnels get here
        default: path.contains("podman") ? "Podman" : "the app that runs it"
        }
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
