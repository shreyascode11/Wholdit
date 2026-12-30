import Foundation

/// Headlines, buttons and hints. Buttons and menus are in Title Case, everything else is in sentence case.
public enum Labels {
    public static let whatsStuck = "What's stuck?"
    public static let dropHint = "Drop a drive, file or folder, or"
    public static let chooseLink = "choose…"
    public static let eject = "Eject"
    public static let tryAgain = "Try Again"
    public static let back = "Back"
    public static let cancel = "Cancel"
    public static let done = "Done"
    public static let showDetails = "Show Details", hideDetails = "Hide Details"
    public static let more = "More"
    public static let quitWholdit = "Quit Wholdit"
    public static let closeWindow = "Close"
    public static let openPanel = "Wholdit. Drop something that is stuck here."
    public static let openWholdit = "Open Wholdit"
    public static let stopWaiting = "Stop Waiting"
    public static let keepWaiting = "Keep Waiting"
    public static let forceQuit = "Force Quit…"
    public static let dropNow = "Drop it. I'll take a look."

    public static func ejectName(_ name: String) -> String { "Eject \(Sentences.clean(name))" }
    public static func alsoEjects(_ names: [String]) -> String { "Also ejects \(list(names))" }
    public static func confirm(_ volume: Volume, _ others: [String]) -> String {
        others.isEmpty ? "If something is holding it, I'll tell you what." : "\(Sentences.clean(volume.name)) shares a disk with \(list(others)). They all eject together."
    }
    public static func confirmEject(_ others: [String]) -> String { others.isEmpty ? eject : "Eject All of Them" }
    /// Also in project.yml, for Finder's menu.
    public static let service = "Check with Wholdit"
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
        "Quit \(Sentences.clean(b.displayName))" + (isOnlyOne ? " and Eject" : "")
    }
    public static func show(_ name: String) -> String { "Show \(Sentences.clean(name))" }

    public static func waitingHeadline(_ b: Blocker) -> String { "Asked \(Sentences.clean(b.displayName)) to quit…" }
    public static func waiting(_ b: Blocker, _ stage: WaitStage) -> String {
        // Only apps have a window with a question in it.
        stage == .asked ? "I'll eject the drive as soon as it closes." : b.canBeShown ? "\(Sentences.clean(b.displayName)) may be asking you to save. Check its window." : "\(Sentences.clean(b.displayName)) hasn't closed yet."
    }
    public static func forceQuestion(_ b: Blocker) -> String { "\(forceHeadline(b)) \(forceWarning)" }
    public static func forceHeadline(_ b: Blocker) -> String { "Force quit \(Sentences.clean(b.displayName))?" }
    public static let forceWarning = "Unsaved changes will be lost."
    public static func forceConfirm(_ b: Blocker) -> String { "Force Quit \(Sentences.clean(b.displayName))" }

    public static let safe = "Safe to unplug"
    public static func out(_ names: [String]) -> String { "\(list(names)) \(names.count == 1 ? "is" : "are") out." }
    public static let couldNot = "That didn't work"

    // MARK: Welcome and settings

    public static let tryPractice = "Try It with a Practice File"
    public static let skip = "Skip"
    public static let welcomeLogin = "So it can tell you who is holding a drive when Finder can't eject it."
    public static let practiceName = "Practice file.txt"
    public static let practiceDone = "That's all there is to it. Now try something that's really stuck."
    public static let practiceFailed = "I couldn't make a practice file. Try it with a file of your own."

    public static let settings = "Settings", settingsMenu = "Settings…"
    public static let openAtLogin = "Open Wholdit when I log in"
    public static let loginNeedsApproval = "macOS needs your OK for this, in System Settings under Login Items."
    /// macOS 12 lets an app add only a helper, not itself.
    public static let addLoginItemYourself = "On macOS 12, add it yourself under Users & Groups, Login Items."
    public static let loginItemSettings = URL(string: "x-apple.systempreferences:com.apple.preferences.users")!
    public static let loginFailed = "macOS didn't allow that change."
    public static let windowSize = "Window size"
    public static let windowSizeHint = "Drag any edge or corner to change it."
    public static let normalSize = "Reset"
    public static let resetWindowSize = "Reset Window Size"
    public static let popSound = "Play a soft pop when something comes free"
    public static func version(_ v: String) -> String { "Wholdit \(v)" }
    public static let about = "Free and open source. Wholdit goes online only to look for a new version."
    public static let sourceCode = "Source Code on GitHub"
    public static let sourceURL = URL(string: "https://github.com/shreyascode11/Wholdit")!

    // MARK: New versions

    public static let checkNow = "Check Now", getUpdate = "Get It"
    public static let looksForUpdates = "Look for new versions"
    public static let looksForUpdatesHint = "Asks Wholdit's website once a day. Sends nothing about you or your Mac."
    public static let getUpdateHint = "Opens Wholdit's website"
    public static func updateIsOut(_ v: AppVersion) -> String { "Wholdit \(v) is out" }
    public static func updateYouHave(_ current: String) -> String { "You have \(current)" }
    /// Under the version in Settings. `nil` before anyone asked.
    @MainActor public static func updateStatus(_ m: UpdateModel) -> String? {
        if m.isChecking { return "Checking…" }
        if let v = m.available { return "\(v) is out." }
        return switch m.result {
        case .newest: "This is the newest version."
        case .failed: "Couldn't reach Wholdit's website. Try again later."
        case .available, nil: nil
        }
    }
    /// Only for the button. News from the daily check waits quietly in the window.
    @MainActor public static func announcement(_ m: UpdateModel) -> String? { m.result == nil ? nil : updateStatus(m) }

    // MARK: Sound

    public static let soundFailed = "Couldn't check for sounds"
    public static let clickToCheck = "Click to check again"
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
    /// What a click on its row does.
    public static func soundHint(_ m: SoundMaker) -> String {
        if m.browser != nil { return "See which tab it is" }
        return m.notificationApp == nil ? "Show \(Sentences.clean(m.blocker?.host?.name ?? soundName(m)))" : "Open the notification settings for \(soundName(m))"
    }

    // MARK: Sound from a browser tab

    private static func quoted(_ t: PlayingTab) -> String { t.title.isEmpty ? "A tab without a name" : "“\(Sentences.clean(t.title))”" }
    public static func tabTitle(_ t: PlayingTab) -> String { t.title.isEmpty ? "A tab without a name" : Sentences.clean(t.title) }
    public static func tabsPlaying(_ tabs: [PlayingTab]) -> String { tabs.count == 1 ? "\(quoted(tabs[0])) is playing" : "\(tabs.count) tabs are playing" }
    public static let lookingForTab = "Looking for the tab…"
    public static let tabPermissionHeadline = "Which tab is it?"
    public static func tabPermission(_ m: SoundMaker) -> String {
        "To see and stop one tab in \(soundName(m)), Wholdit needs the Accessibility permission. It only reads tab names and presses the buttons on a tab and play/pause."
    }
    public static let givePermission = "Give Permission…"
    /// macOS doesn't tell why it says no, so the second one only says what may be the reason.
    public static func permissionHint(hasAsked: Bool) -> String {
        hasAsked ? "Switch on Wholdit in the list. Is it already on? Then the switch may belong to an older version: select Wholdit there, click the minus button, and press \(givePermission) again."
            : "macOS says that this lets an app control your Mac. Switch on Wholdit in the list, then come back. This window notices it by itself."
    }
    public static func browserHeadline(_ m: SoundMaker) -> String { "\(soundName(m)) is using the speakers" }
    public static func inBrowser(_ m: SoundMaker) -> String { "In \(soundName(m))." }
    public static let noTabFound = "I can't see which tab it is. It may be a call, a small floating video, or one of so many tabs that it doesn't fit. If it's on another desktop, go there once, and I'll find it."
    public static let pauseTab = "Pause"
    public static let muteTab = "Mute Tab"
    public static let mute = "Mute"
    public static let closeTab = "Close Tab"
    public static let closeIt = "Close"
    public static let showTab = "Show Tab"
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

    private static func times(_ n: Int) -> String { n == 2 ? "twice" : "\(n) times" }
    public static func focusRowDetail(_ j: FocusJump) -> String {
        let ago = j.age < 60 ? "just now" : "\(Sentences.duration(j.age)) ago"
        return "Jumped to the front " + (j.count > 1 ? "\(times(j.count)), \(j.age < 60 ? "" : "last ")" : j.whileTyping ? "while you were typing, " : "") + ago
    }
    public static func focusHeadline(_ j: FocusJump) -> String { "\(Sentences.clean(j.blocker.displayName)) jumped to the front" }
    /// Only what was seen. Another app may have opened it, and macOS doesn't say so.
    public static func focusExplain(_ j: FocusJump) -> String {
        let what = j.whileTyping ? "You were typing when it came forward, and you hadn't clicked anything." : "You hadn't clicked or typed anything just before."
        let often = j.count > 1 ? " It did this \(times(j.count)) in the last hour." : ""
        let fix = j.blocker.kind == .system ? "It's part of macOS, so it probably has a question or a message for you. Look for its window."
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

    // MARK: Running without a window

    public static let hidden = "Running without a window"
    public static let hiddenFailed = "Couldn't check for apps without a window"
    public static let noneHidden = "I didn't find any. An app that only hides its window isn't listed."
    private static func appName(_ b: Blocker) -> String { Sentences.clean(b.bundlePath.map(AppPath.appName) ?? b.displayName) }
    /// In the row on the start screen. Two names fit.
    public static func hiddenSummary(_ apps: [HiddenApp]) -> String {
        let names = apps.map(\.blocker.displayName)
        return names.count > 2 ? list([names[0], "\(names.count - 1) more"]) : list(names)
    }
    public static func hiddenLine(_ r: HiddenReport?) -> String? {
        guard let r else { return lookingForSleep }
        return !r.isReliable ? "\(hiddenFailed)." : r.apps.isEmpty ? (r.ended.isEmpty ? noneHidden : nil) : "Still open, even though you can't see them."
    }
    /// macOS closes some apps by itself when they have no window, and doesn't say so.
    public static func hiddenEnded(_ r: HiddenReport?) -> String? {
        guard let apps = r?.ended, !apps.isEmpty else { return nil }
        return "macOS closed \(list(apps.map(\.name))) by itself. The Dock still shows \(apps.count == 1 ? "it" : "them") as open. To clear that, I open \(apps.count == 1 ? "it out of sight and quit it" : "them out of sight and quit them") again."
    }
    public static func endedSummary(_ apps: [EndedApp]) -> String { apps.count == 1 ? "1 app only looks open" : "\(apps.count) apps only look open" }
    /// Two names fit.
    public static func endedNames(_ apps: [EndedApp]) -> String { apps.count > 2 ? list([apps[0].name, "\(apps.count - 1) more"]) : list(apps.map(\.name)) }
    public static func hiddenHeadline(_ r: HiddenReport?) -> String { r.map { $0.isReliable && $0.apps.isEmpty && !$0.ended.isEmpty } == true ? (r?.ended.count == 1 ? "It only looks open" : "They only look open") : hidden }
    public static let endedDetail = "Closed by macOS"
    public static let removeDot = "Remove Dot", removeAllDots = "Remove All Dots"
    public static func removeDotSpoken(_ app: EndedApp) -> String { "Remove the dot of \(Sentences.clean(app.name)) in the Dock" }
    public static func dotStays(_ apps: [EndedApp]) -> String? {
        apps.isEmpty ? nil : "macOS keeps showing \(list(apps.map(\.name))). Open \(apps.count == 1 ? "it, then quit it" : "them, then quit them") yourself, and the dot goes away."
    }
    public static let checkHidden = "Apps Without a Window…"
    public static func hiddenRowDetail(_ a: HiddenApp) -> String { "\(a.blocker.isInvisible ? "Works out of sight" : "No window"), open for \(Sentences.duration(a.age))" }
    public static func hiddenHeadline(_ b: Blocker) -> String { b.isInvisible ? "An invisible \(appName(b)) is running" : "\(appName(b)) has no window open" }
    static func invisibleScope(_ b: Blocker) -> String { "Only this copy closes, not the normal \(appName(b))." }
    /// Who started it isn't known: that program has often closed since.
    public static func hiddenExplain(_ a: HiddenApp) -> String {
        "It has been open for \(Sentences.duration(a.age)). " + (a.blocker.isInvisible
            ? "Tests and AI tools often start one to work out of sight. If nothing needs it any more, you can quit it. \(invisibleScope(a.blocker))"
            : "That's normal: many apps stay open after their last window closes. If you don't need it, you can quit it.")
    }
    public static func quitHidden(_ b: Blocker) -> String { b.isInvisible ? "Quit This Copy" : "Quit \(appName(b))" }
    public static func waitingForHidden(_ b: Blocker, _ stage: WaitStage) -> String { stage == .asked ? "It should close in a moment." : waiting(b, stage) }
    public static let hiddenClosed = "It isn't running any more."
    public static func announcement(_ s: HiddenState) -> String? {
        switch s {
        case .idle: nil
        case .shown(let a, let note): note ?? hiddenHeadline(a.blocker)
        case .waiting(let a, let stage): stage == .asked ? waitingHeadline(a.blocker) : waitingForHidden(a.blocker, stage)
        case .closed(let name): "\(sleepReleasedHeadline(name)). \(hiddenClosed)"
        }
    }

    // MARK: Sleep

    public static let lookingForSleep = "Looking…"
    public static let neverSleeps = "Your Mac is set to never sleep by itself. You can change that in \(settingsApp), under Battery or Energy."
    public static let sleepFailed = "Couldn't check what keeps your Mac awake"
    public static let canSleepNow = "Your Mac can sleep again."
    public static let checkingSleep = "Checking if your Mac can sleep…"

    private static func ago(_ h: SleepHolder) -> String? { h.age.map(Sentences.duration) }
    public static func sleepRowDetail(_ h: SleepHolder) -> String { "Keeping your Mac \(h.keepsScreenOn ? "and screen " : "")awake" + (ago(h).map { " for \($0)" } ?? "") }
    /// What keeps it awake when no app does.
    public static func sleepNote(_ r: SleepReport) -> String? {
        if r.neverSleeps { return neverSleeps }
        return r.mine.isEmpty && !r.system.isEmpty ? "macOS itself is keeping your Mac awake (\(list(r.system.map(\.blocker.displayName)))). That usually passes." : nil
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
        return left.canSleep ? canSleepNow : left.isReliable ? sleepNote(left) ?? "\(sleepFailed)." : "\(sleepFailed)."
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

    // MARK: Camera, microphone and screen

    public static let checkSensors = "Camera, Microphone, Screen…"
    public static let sensorsHeadline = "Who's using your camera?"
    public static let sensorsFailed = "Couldn't check your camera, microphone and screen"
    static func sensorNames(_ s: [Sensor]) -> String { list(s.map { switch $0 { case .camera: "camera"; case .microphone: "microphone"; case .screen: "screen" } }) }
    private static func capitalized(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
    private static func isScreenOnly(_ u: SensorUse) -> Bool { u.sensors == [.screen] }

    public static func sensorName(_ u: SensorUse) -> String { u.blocker.map { Sentences.clean($0.displayName) } ?? "Your \(sensorNames(u.sensors)) is on" }
    public static func sensorRowDetail(_ u: SensorUse) -> String {
        guard u.blocker != nil else { return "macOS doesn't say for which app" }
        let what = isScreenOnly(u) ? "Capturing your screen" : "Using your \(sensorNames(u.sensors))"
        if let ended = u.ended { return "\(isScreenOnly(u) ? "Captured your screen" : "Used your \(sensorNames(u.sensors))") until \(ended < 60 ? "just now" : "\(Sentences.duration(ended)) ago")" }
        return what + (u.age.map { " for \(Sentences.duration($0))" } ?? "")
    }
    public static func sensorsLine(_ r: SensorReport?) -> String? {
        guard let r else { return lookingForSleep }
        if !r.on.isEmpty { return nil }
        return r.isReliable ? "Nobody. The camera, the microphone and the screen are not in use." : "\(sensorsFailed). macOS shows a coloured dot in the menu bar while one of them is in use."
    }
    public static func sensorHeadline(_ u: SensorUse) -> String {
        guard let b = u.blocker else { return sensorName(u) }
        return "\(Sentences.clean(b.displayName)) is \(sensorUsing(u))"
    }
    private static func sensorUsing(_ u: SensorUse) -> String { isScreenOnly(u) ? "capturing your screen" : "using your \(sensorNames(u.sensors))" }
    /// Only that it is on. Whether that is right, only the user knows.
    public static func sensorExplain(_ u: SensorUse) -> String {
        guard let b = u.blocker else { return "macOS doesn't tell me for which app. Close the apps that can make calls or take pictures, and look again." }
        let since = u.age.map { "For \(Sentences.duration($0))." }
        let why = isScreenOnly(u) ? "That's normal while you share or record your screen." : "That's normal during a call or a recording."
        let fix = b.kind == .system ? "It's part of macOS, so I leave it alone." : b.quitTarget == nil ? "I can't quit it safely, so close it yourself." : "If you didn't expect it, you can quit it."
        return [since, why, fix].compactMap { $0 }.joined(separator: " ")
    }
    public static func sensorQuit(_ b: Blocker) -> String { (b.kind == .app ? "Quit " : "Stop ") + Sentences.clean(b.displayName) }
    /// Where macOS lists the apps that may use it.
    public static let sensorAllowed = "Who may use it?"
    static func sensorSettings(_ s: Sensor) -> URL {
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + (s == .camera ? "Camera" : s == .microphone ? "Microphone" : "ScreenCapture"))!
    }
    public static func waitingForSensor(_ u: SensorUse, _ b: Blocker, _ stage: WaitStage) -> String {
        stage == .asked ? "Then I'll check if your \(sensorNames(u.sensors)) \(u.sensors.count == 1 ? "is" : "are") free." : b.kind == .app ? waiting(b, stage) : "\(Sentences.clean(b.displayName)) hasn't closed yet."
    }
    public static let checkingSensors = "Checking if it's off…"
    /// Only says "off" after a look that really saw it.
    public static func sensorReleased(_ u: SensorUse, _ left: SensorReport) -> String {
        let still = left.on.filter { !Set($0.sensors).isDisjoint(with: u.sensors) }
        if let other = still.first { return other.blocker.map { "\(Sentences.clean($0.displayName)) is still \(sensorUsing(other))." } ?? "Your camera is still on. macOS doesn't say for which app." }
        return u.sensors == [.screen] ? "Nothing is capturing your screen any more." : "Your \(sensorNames(u.sensors)) \(u.sensors.count == 1 ? "is" : "are") off."
    }
    public static func announcement(_ s: SensorState) -> String? {
        switch s {
        case .idle: nil
        case .shown(let u, let note): note ?? sensorHeadline(u)
        case .waiting(let u, let b, let stage): stage == .asked ? waitingHeadline(b) : waitingForSensor(u, b, stage)
        case .checking: checkingSensors
        case .released(let u, let left): "\(sleepReleasedHeadline(u.blocker?.displayName ?? "")). \(sensorReleased(u, left))"
        }
    }

    // MARK: Shortcuts

    public static let checkShortcuts = "Shortcuts Not Working…"
    private static let blocksShortcuts = "is blocking your shortcuts"
    private static let normalForPasswords = "This is normal while you type a password."
    private static let lockAndUnlock = "Lock your Mac with Control\u{2011}Command\u{2011}Q and unlock it. If that doesn't help, restart it."
    /// Only the one from Apple. Its menu has a switch that hides the typing for as long as Terminal is in front.
    static func isTerminal(_ b: Blocker) -> Bool { b.bundlePath.map(ProcessGuard.standardized) == "/System/Applications/Utilities/Terminal.app" }

    public static func shortcutRowName(_ h: SecureHolder) -> String { h.blocker.map { Sentences.clean($0.displayName) } ?? "Your shortcuts are blocked" }
    public static func shortcutRowDetail(_ h: SecureHolder) -> String {
        switch h {
        case .app: "Blocking your shortcuts"
        case .lockScreen: "By the lock screen"
        case .gone, .unnamed: "macOS doesn't say by which app"
        }
    }
    public static func shortcutHeadline(_ s: ShortcutState) -> String {
        switch s {
        case .idle, .looking: "Checking your shortcuts…"
        case .shown(.free, _): "Nothing is blocking your shortcuts"
        case .shown(.inFront(let b?, stillOn: false), _): "\(Sentences.clean(b.displayName)) was hiding your typing"
        case .shown(.inFront, _): "Your typing is hidden right now"
        case .shown(.stuck(.app(let b)), _): "\(Sentences.clean(b.displayName)) \(blocksShortcuts)"
        case .shown(.stuck(.unnamed), _): "Something \(blocksShortcuts)"
        case .shown(.stuck, _): "Your shortcuts are blocked"
        case .waiting(let b, _): waitingHeadline(b)
        case .checking: "Checking your shortcuts…"
        case .released(let name?): sleepReleasedHeadline(name)
        case .released(nil): "Nothing \(blocksShortcuts) any more"
        }
    }
    public static func shortcutLine(_ s: ShortcutState) -> String? {
        switch s {
        case .idle: nil
        case .looking(let after): (after.map { "\(sleepReleasedHeadline($0)), but something still hides your typing. " } ?? "") + "This can take 10 seconds. Please don't switch apps."
        case .shown(.free, _): "If one still doesn't work, two apps may be using the same shortcut. I can't see that."
        case .shown(.inFront(let b?, stillOn: false), _):
            isTerminal(b) ? "\(normalForPasswords) If it's always like that, click Secure Keyboard Entry in the Terminal menu to switch it off."
                : "\(normalForPasswords) It stopped when you left \(Sentences.clean(b.displayName))."
        case .shown(.inFront, _): "\(normalForPasswords) If you aren't, press \(checkAgain) and don't switch apps for 10 seconds."
        case .shown(.stuck(let h), _): shortcutExplain(h)
        case .waiting(let b, let stage): waitingForShortcuts(b, stage)
        case .checking(let b): "\(sleepReleasedHeadline(b.displayName))."
        case .released(let name): name == nil ? "Try your shortcut again." : "Nothing \(blocksShortcuts) any more."
        }
    }
    private static func shortcutExplain(_ h: SecureHolder) -> String {
        switch h {
        case .app(let b):
            if isTerminal(b) { return "Open the Terminal menu and click Secure Keyboard Entry to switch it off." }
            if b.kind == .system { return "It's part of macOS, so I leave it alone. Look for a window that asks for a password." }
            return "It still thinks you're typing a password." + (b.quitTarget == nil ? " I can't quit it safely, so close it yourself." : "")
        case .lockScreen: return "The lock screen still hides your typing. \(lockAndUnlock)"
        case .gone: return "The app that did it has closed, but macOS hasn't noticed. \(lockAndUnlock)"
        case .unnamed: return "An app still thinks you're typing a password, and macOS doesn't say which one. Close open password windows, then quit the apps where you typed one, one by one. Keep this window open, and I'll say when it's off."
        }
    }
    static func waitingForShortcuts(_ b: Blocker, _ stage: WaitStage) -> String { stage == .asked ? "Then I'll check if your shortcuts are free." : b.kind == .app ? waiting(b, stage) : "\(Sentences.clean(b.displayName)) hasn't closed yet." }
    public static func announcement(_ s: ShortcutState) -> String? {
        switch s {
        case .idle: nil
        case .waiting(let b, let stage): stage == .asked ? waitingHeadline(b) : waitingForShortcuts(b, stage)
        case .looking, .checking: shortcutHeadline(s)
        case .shown(_, let note?): "\(note) \(shortcutHeadline(s))"
        case .shown, .released: [shortcutHeadline(s), shortcutLine(s)].compactMap { $0 }.joined(separator: ". ")
        }
    }

    // MARK: Internet

    public static let checkNet = "Internet Use…"
    private static let usesMost = "using the most internet"
    /// After a while, it's only known how it was.
    private static func netIs(_ r: NetReport) -> String { r.isOld ? "was" : "is" }

    /// In the list.
    public static func netName(_ u: NetUse) -> String {
        switch u.service {
        case .iCloud: "iCloud"
        case .update: "Software Update"
        case .timeMachine: "Time Machine"
        case .downloads: "macOS, in the background"
        case .core: "macOS itself"
        case nil: u.blocker.map { Sentences.clean($0.displayName) } ?? "Something that has closed"
        }
    }
    public static func netRowDetail(_ u: NetUse) -> String { netSpeed(u) }
    /// Only the directions that matter, the bigger one first.
    private static func netSpeed(_ u: NetUse) -> String {
        // In steps with types, because the compiler of macOS 15 gives up on one long line.
        let down: (speed: Double, name: String) = (u.down, "down"), up: (speed: Double, name: String) = (u.up, "up")
        let least: Double = max(1000, u.total / 50)
        let both = u.up > u.down ? [up, down] : [down, up]
        return both.filter { $0.speed >= least }.map { "\(netSize($0.speed)) \($0.name)" }.joined(separator: ", ")
    }
    static func netSize(_ bytes: Double) -> String {
        let (value, unit) = bytes < 999_500 ? (bytes / 1e3, "KB") : bytes < 999_500_000 ? (bytes / 1e6, "MB") : (bytes / 1e9, "GB")
        let tenths = (value * 10).rounded()
        return tenths >= 100 || Int(tenths) % 10 == 0 ? "\(Int(value.rounded())) \(unit)" : "\(Int(tenths) / 10).\(Int(tenths) % 10) \(unit)"
    }
    /// What macOS does, in plain words. Only for the direction that fits.
    private static func netDoing(_ u: NetUse, _ r: NetReport) -> String? {
        switch u.service {
        case .iCloud: "iCloud \(netIs(r)) syncing"
        case .update where u.down > u.up: "macOS \(netIs(r)) downloading an update"
        case .timeMachine where u.up > u.down: "Time Machine \(netIs(r)) backing up"
        case .downloads: "macOS \(netIs(r)) \(u.down > u.up ? "downloading" : "sending") something"
        default: nil
        }
    }
    public static func netHeadline(_ s: NetState) -> String {
        switch s {
        case .idle, .measuring: "Watching for 5 seconds…"
        case .shown(let r, _, _) where !r.isReliable: "I couldn't measure your internet"
        case .shown(let r, let picked?, _): netDoing(picked, r) ?? "\(netName(picked)) \(netIs(r)) using your internet"
        case .shown(let r, nil, _):
            if let first = r.leader { netDoing(first, r) ?? (first.blocker == nil ? "Something has just closed" : "\(netName(first)) \(netIs(r)) \(usesMost)") }
            else if r.uses.count > 1 { "\(netName(r.uses[0])) and \(netName(r.uses[1])) \(r.isOld ? "were" : "are") \(usesMost)" }
            else { "Your internet \(netIs(r)) quiet" }
        case .waiting(_, _, let b, _): waitingHeadline(b)
        case .released(let name, _): sleepReleasedHeadline(name)
        }
    }
    public static func netLine(_ s: NetState) -> String? {
        switch s {
        case .idle, .measuring(after: nil): "I look at how much each app moves, never at websites."
        case .measuring(let use?): "\(sleepReleasedHeadline(use.blocker?.displayName ?? "")). Now I'll check who still uses it."
        case .shown(let r, _, _) where !r.isReliable: "macOS didn't give me a clear answer. That can happen when your Mac went to sleep in between."
        case .shown(let r, let picked, _):
            if let use = picked ?? r.leader { netExplain(use, isOld: r.isOld) }
            else { r.uses.isEmpty ? r.isOld ? "No app moved more than a trickle \(netEarlier)." : "No app moves more than a trickle right now." : "The speeds are for each second, \(r.isOld ? netEarlier : "right now"). \(netHome)" }
        case .waiting(_, _, let b, let stage): waitingForNet(b, stage)
        case .released(_, let r): !r.isReliable ? "I couldn't check who else uses your internet." : r.uses.isEmpty ? "Your internet is quiet now." : "\(netHeadline(.shown(r, nil, note: nil))) now."
        }
    }
    private static let netEarlier = "a moment ago", netHome = "This can include your home network."
    private static func netExplain(_ u: NetUse, isOld: Bool) -> String {
        let amount = "\(netSpeed(u).replacingOccurrences(of: ", ", with: " and ")) each second"
        guard let b = u.blocker else { return "It moved \(amount), and closed before I could name it." }
        let speed = "\(amount), \(isOld ? netEarlier : "right now")."
        let more: String? = switch u.service {
        case .downloads: "It's for an app or iCloud, and macOS doesn't say which."
        case .core: "It's part of macOS, so I leave it alone. A network drive can be the reason."
        case .iCloud, .update, .timeMachine: "It's part of macOS, so I leave it alone."
        case nil:
            b.kind == .system ? "It's part of macOS, so I leave it alone." : b.quitTarget == nil ? "I can't quit it safely, so close it yourself." : nil
        }
        return [speed, more, [.iCloud, .update, .downloads].contains(u.service) ? nil : netHome].compactMap { $0 }.joined(separator: " ")
    }
    /// The traffic of all apps goes through it.
    public static func netNote(_ r: NetReport) -> String? { r.hasVPN && !r.uses.isEmpty ? "A VPN is on. Its app can be listed too, because everything goes through it." : nil }
    static func waitingForNet(_ b: Blocker, _ stage: WaitStage) -> String { stage == .asked ? "Then I'll check who still uses your internet." : b.kind == .app ? waiting(b, stage) : "\(Sentences.clean(b.displayName)) hasn't closed yet." }
    public static func announcement(_ s: NetState) -> String? {
        switch s {
        case .idle: nil
        case .measuring: netHeadline(s)
        case .waiting(_, _, let b, let stage): stage == .asked ? waitingHeadline(b) : waitingForNet(b, stage)
        case .shown(var r, let picked, let note):
            // Not again when it has only become older.
            { r.isOld = false; return [note, netHeadline(.shown(r, picked, note: note)), (picked ?? r.leader).map(netSpeed)].compactMap { $0 }.joined(separator: ". ") }()
        case .released: [netHeadline(s), netLine(s)].compactMap { $0 }.joined(separator: ". ")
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
    public static func unlockAll(_ count: Int) -> String { "Unlock \(Sentences.things(count).replacingOccurrences(of: "thing", with: "Thing"))" }
    public static func unlockQuestion(_ count: Int) -> String { "Unlock \(Sentences.things(count))?" }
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
    /// In the row on the start screen, which is only there when some are in use.
    public static func portsSummary(_ list: PortList) -> String { list.isReliable ? "\(list.mine.count) in use, for developers" : "Couldn't get the list" }
    /// On the page with all of them.
    public static func portsLine(_ list: PortList?) -> String {
        guard let list else { return lookingForPorts }
        return !list.isReliable ? portsFailed : list.mine.isEmpty ? noPorts : "\(list.mine.count) in use by your apps."
    }
    public static let checkPort = "Check a Port…"
    public static let refresh = "Look Again"
    public static let checkAnother = "Check another port"
    public static let portExample = "Number"
    public static let check = "Check"
    public static let lookingForPorts = "Looking for ports in use…"
    public static let noPorts = "None of your apps are using a port."
    public static let portsFailed = "I couldn't get the list of ports."
    public static let hiddenPorts = "macOS hides ports that belong to other users. Type a number to check one."
    public static let copyCommand = "Copy Command"
    public static let copied = "Copied"
    static let settingsApp = OlderMac.hasSystemPreferences ? "System Preferences" : "System Settings"
    public static let openSettings = "Open \(settingsApp)"
    public static let checkAgain = "Check Again"
    public static let notSureYet = "Not sure yet"
    public static let edit = "Edit", cut = "Cut", copy = "Copy", paste = "Paste", selectAll = "Select All"

    public static func systemPorts(_ count: Int, isShown: Bool) -> String { isShown ? "Hide System Ports" : "Show System Ports (\(count))" }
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
    public static func portRowSpoken(_ r: PortReport) -> String { "Port \(r.port), \(portRow(r))" }
    public static func portHeadline(_ r: PortReport) -> String {
        guard r.holders.count <= 1 else { return "\(r.holders.count) things are using port \(r.port)" }
        guard let h = r.holders.first else { return "Port \(r.port) is in use" }
        if case .container = h.advice { return "A container is using port \(r.port)" }
        return "\(Sentences.clean(h.blocker.displayName)) is using port \(r.port)"
    }
    /// Under the headline: where it comes from, how long it has been running, and what to know before pressing the button.
    public static func line(_ r: PortReport) -> String? {
        guard r.holders.count <= 1 else { return nil }
        guard let h = r.holders.first else { return r.availability == .taken ? "macOS won't show me what is using it. Restarting your Mac may free it." : Sentences.completeness(r) }
        if case .container = h.advice { return "Stop it in \(containerApp(h))." }
        let age = h.blocker.kind == .devTool || h.blocker.kind == .unknown ? h.age.map { "running for \(Sentences.duration($0))" } : nil
        let facts = [h.blocker.project.map { "from `\(Sentences.clean($0))`" }, age].compactMap { $0 }.joined(separator: ", ")
        return joined([facts.isEmpty ? nil : facts.prefix(1).uppercased() + facts.dropFirst() + ".", explain(h)])
    }
    /// In a list under a headline that names the port.
    public static func portHolder(_ h: PortHolder) -> String {
        [Sentences.clean(h.blocker.displayName), h.blocker.project.map { "from `\(Sentences.clean($0))`" }, h.blocker.kind == .app ? nil : h.age.map { "running for \(Sentences.duration($0))" }].compactMap { $0 }.joined(separator: ", ") + "."
    }
    public static func portFree(_ port: UInt16) -> String { "Port \(port) is free" }
    public static let portReady = "You can use it now."
    /// "Free Port 3000" is only promised when nothing else holds it, and never for an app, because the whole app closes.
    public static func free(_ h: PortHolder, port: UInt16, isOnlyOne: Bool) -> String {
        h.blocker.kind == .app || !isOnlyOne ? "Quit \(Sentences.clean(h.blocker.displayName))" : "Free Port \(port)"
    }
    public static func explain(_ h: PortHolder) -> String? {
        switch h.advice {
        case .quit: h.blocker.isInvisible ? invisibleScope(h.blocker) : h.blocker.kind == .app ? "To free the port, the whole app has to quit." : nil
        case .container: nil
        case .airPlay: "This is AirPlay Receiver. You can turn it off in \(settingsApp), under \(OlderMac.hasSystemPreferences ? "Sharing" : "AirDrop & Handoff")."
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
        return h.blocker.canBeShown ? "\(name) may be asking you to save. Check its window." : "\(name) hasn't closed yet."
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
    public static let airPlaySettings = URL(string: "x-apple.systempreferences:" + (OlderMac.hasSystemPreferences ? "com.apple.preferences.sharing" : "com.apple.AirDrop-Handoff-Settings.extension"))!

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
