#if DEBUG
import Foundation

/// Made-up screens, for looking at the design. Not in release builds.
extension DriveModel {
    public static func samples() -> [(name: String, model: DriveModel)] {
        func volume(_ n: String) -> Volume { Volume(url: URL(fileURLWithPath: "/Volumes/\(n)"), name: n, disk: "disk9", isInternal: false, isRoot: false, isVisible: true) }
        func id(_ pid: pid_t, _ path: String) -> ProcessIdentity { ProcessIdentity(pid: pid, startSeconds: 1, startMicroseconds: 1, executablePath: path, userID: 501) }
        func blocker(_ name: String, _ kind: Blocker.Kind, _ path: String, _ e: [Evidence], quit: Bool = true, host: HostApp? = nil, bundle: String? = nil) -> Blocker {
            let i = id(4242, path); return Blocker(id: UUID(), displayName: name, kind: kind, processes: [i], evidence: e, quitTarget: quit ? i : nil, host: host, bundlePath: bundle)
        }
        var usb = volume("SANDISK 64"), long64 = volume("A drive with a really long name for testing")
        (usb.format, long64.format) = (.exFAT, .apfs)
        let preview = blocker("Preview", .app, "/System/Applications/Preview.app/Contents/MacOS/Preview", [.openFile("/Volumes/SANDISK 64/Notes.pdf")], bundle: "/System/Applications/Preview.app")
        let shell = blocker("zsh", .shell, "/bin/zsh", [.workingFolder("/Volumes/SANDISK 64/Projects")], quit: false, host: HostApp(name: "Terminal", identity: id(1, "/x")))
        let spotlight = blocker("Spotlight", .system, "/System/Library/mds", [], quit: false)
        let long = blocker("Node", .devTool, "/opt/homebrew/bin/node", [.openFile("/Volumes/SANDISK 64/a very long file name that keeps going नमस्ते दुनिया and does not stop.mp4"), .openFile("/b")])
        func problem(_ b: [Blocker], _ c: Completeness = .complete, note: String? = nil) -> DriveProblem { DriveProblem(volume: usb, stuckName: usb.name, blockers: b, completeness: c, note: note) }
        let states: [(String, DriveState)] = [
            ("idle", .idle), ("idle-empty", .idle), ("confirming", .confirming(usb, others: ["Backup", "Photos"])), ("inspecting", .inspecting(usb)),
            ("blocked", .blocked(problem([preview]))), ("blocked-many", .blocked(problem([preview, shell, spotlight, long], .partial("it took too long")))),
            ("blocked-lots", .blocked(problem((1...9).map { blocker("Node", .devTool, "/opt/homebrew/bin/node", [.openFile("/Volumes/SANDISK 64/part \($0).mp4")]) }))),
            ("unknown", .blocked(problem([], .blockedButUnknown))), ("blocked-shared", .blocked(DriveProblem(volume: usb, stuckName: usb.name, blockers: [preview], completeness: .complete, others: ["Backup", "Photos"]))),
            ("changed", .blocked(problem([preview], note: Sentences.changedWhileLooking))),
            ("waiting", .waiting(problem([preview]), for: preview, stage: .asked)), ("waiting-save", .waiting(problem([preview]), for: preview, stage: .mayBeSaving)),
            ("waiting-force", .waiting(problem([preview]), for: preview, stage: .canForce)), ("done", .done(["SANDISK 64"])), ("done-two", .done(["Photos", "Backup"])),
            ("failed", .failed(Sentences.vanished("SANDISK 64"))), ("still-held", .failed(Sentences.stillHeld("SANDISK 64", by: nil))),
        ]
        return states.map { name, state in
            let m = DriveModel(); m.state = state
            if name != "idle-empty" { m.drives = [usb, long64, volume("Photos")]; m.companions = [m.drives[2].id: ["Backup"]] }
            return (name, m)
        }
    }
}

extension DriveModel {
    /// Jumps to a made-up state, to film the window. Nothing is ejected or quit.
    public func pretend(_ state: DriveState, drives: Int? = nil) { self.state = state; if let drives { self.drives = Array(self.drives.prefix(drives)) } }
}

extension FormatModel {
    public static func samples() -> [(name: String, model: FormatModel)] {
        func usb(_ format: DriveFormat, readOnly: Bool = false) -> Volume {
            var v = Volume(url: URL(fileURLWithPath: "/Volumes/SANDISK 64"), name: "SANDISK 64", disk: "disk9", isInternal: false, isRoot: false, isVisible: true)
            (v.format, v.isReadOnly, v.device, v.diskBytes) = (format, readOnly, "disk9s1", 64_023_257_088)
            return v
        }
        var tally = DriveTally(); (tally.files, tally.bytes) = (1_204, 12_400_000_000)
        var odd = tally; odd.oddNames = ["What is this?.pdf", "b:c"]
        let folder = URL(fileURLWithPath: "/Users/me/Downloads/SANDISK 64 copy"), mac = usb(.apfs), both = usb(.exFAT)
        func copy(_ t: DriveTally, trash: Bool = false) -> SavedCopy { SavedCopy(volume: mac, folder: folder, original: t, copy: t, leavesTrash: trash) }
        func p(_ done: Int64, _ checking: Bool = false) -> CopyProgress { CopyProgress(done: done, total: tally.bytes * 2, isChecking: checking) }
        let states: [(String, FormatState)] = [
            ("format-mac", .shown(mac)), ("format-both", .shown(both)), ("format-fat32", .shown(usb(.fat32))), ("format-ntfs", .shown(usb(.ntfs, readOnly: true))), ("format-locked", .shown(usb(.exFAT, readOnly: true))),
            ("format-measuring", .measuring(mac)), ("format-copying", .copying(mac, p(4_100_000_000), isBack: false)), ("format-comparing", .copying(mac, p(19_000_000_000, true), isBack: false)),
            ("format-saved", .saved(copy(tally), wrong: nil)), ("format-saved-trash", .saved(copy(tally, trash: true), wrong: nil)), ("format-wrong", .saved(copy(tally), wrong: .apfs)), ("format-rechecking", .rechecking(copy(tally))),
            ("format-erased", .erased(copy(tally), both)), ("format-back", .copying(both, p(9_000_000_000), isBack: true)), ("format-done", .finished(both, copy(tally))), ("format-done-names", .finished(both, copy(odd))),
            ("format-no-room", .failed(mac, .noRoom(needed: 12_900_000_000, free: 8_100_000_000), copy: nil, unfinished: nil)), ("format-other-parts", .failed(mac, .otherParts, copy: nil, unfinished: nil)), ("format-empty", .failed(mac, .nothingOnIt, copy: nil, unfinished: nil)),
            ("format-incomplete", .failed(mac, .incomplete(["a/lecture.mp4", "b.pdf", "c", "d"]), copy: nil, unfinished: URL(fileURLWithPath: "/Users/me/Downloads/SANDISK 64 copy (not finished)"))), ("format-changed", .failed(mac, .driveChanged, copy: copy(tally), unfinished: nil)),
        ]
        return states.map { name, state in let m = FormatModel(); m.state = state; m.isOpen = true; return (name, m) }
    }
}

extension FileModel {
    public static func samples() -> [(name: String, model: FileModel)] {
        func blocker(_ name: String, _ kind: Blocker.Kind, _ path: String, _ e: [Evidence], quit: Bool = true, host: HostApp? = nil, bundle: String? = nil) -> Blocker {
            let i = ProcessIdentity(pid: 4242, startSeconds: 1, startMicroseconds: 1, executablePath: path, userID: 501)
            return Blocker(id: UUID(), displayName: name, kind: kind, processes: [i], evidence: e, quitTarget: quit ? i : nil, host: host, bundlePath: bundle)
        }
        func url(_ n: String) -> URL { URL(fileURLWithPath: "/Users/me/Documents/\(n)") }
        func ids(_ n: Int) -> [FileID] { (0..<n).map { FileID(path: "/x/\($0)", stat()) } }
        func problem(_ u: URL, _ f: [Finding], _ c: Completeness = .complete, note: String? = nil) -> FileProblem { FileProblem(url: u, findings: f, completeness: c, note: note) }
        func plain(_ r: Reason) -> Finding { Finding(reason: r, remedy: .explainOnly) }
        let notes = url("Notes.pdf"), long = url("A very long file name that keeps going नमस्ते दुनिया and does not stop.mp4"), project = URL(fileURLWithPath: "/Users/me/Documents/node_modules", isDirectory: true)
        let preview = blocker("Preview", .app, "/System/Applications/Preview.app/Contents/MacOS/Preview", [.openFile(notes.path)], bundle: "/System/Applications/Preview.app")
        let host = HostApp(name: "Terminal", identity: preview.processes[0])
        let shell = blocker("zsh", .shell, "/bin/zsh", [.workingFolder(project.path)], quit: false, host: host)
        let held = Finding(reason: .heldBy(preview), remedy: .quit(preview)), inside = Finding(reason: .heldBy(shell), remedy: .reveal(host.identity))
        let locked = Finding(reason: .locked(itself: .file, inside: 0), remedy: .unlock(ids(1)))
        let states: [(String, FileState)] = [
            ("file-checking", .inspecting(long, checked: nil)), ("file-checking-big", .inspecting(project, checked: 128_400)),
            ("file-open", .found(problem(notes, [held]))), ("file-locked", .found(problem(notes, [locked]))), ("file-both", .found(problem(long, [locked, held]))),
            ("file-folder-locked", .found(problem(notes, [Finding(reason: .folderLocked("Projects"), remedy: .unlock(ids(1)))]))),
            ("file-many-locked", .found(problem(project, [Finding(reason: .locked(itself: .folder, inside: 12), remedy: .unlock(ids(13))), inside], .partial("it took too long")))),
            ("file-confirm", .confirmingUnlock(problem(project, []), ids(13))),
            ("file-no-permission", .found(problem(notes, [plain(.noPermission(folder: "shared")), plain(.accessRule(.file)), held]))),
            ("file-system", .found(problem(url("Safari.app"), [plain(.protectedBySystem)]))), ("file-read-only", .found(problem(notes, [plain(.readOnlyVolume)]))),
            ("file-disk-image", .found(problem(url("Installer.dmg"), [Finding(reason: .openAsDisk("Installer"), remedy: .eject(url("Installer")))]))),
            ("file-missing", .found(problem(notes, [plain(.missing)]))), ("file-unknown", .found(problem(notes, [plain(.notAllowed)]))),
            ("file-partial", .found(problem(project, [], .partial("it took too long")))), ("file-first-of-many", .found(problem(notes, [locked], note: Sentences.oneAtATime))),
            ("file-waiting", .waiting(problem(notes, [held]), for: preview, stage: .asked)), ("file-clear", .clear(notes)), ("file-free", .free(long)),
            ("trash-checking", .inspecting(Trash.folder, checked: nil)), ("trash-open", .found(problem(Trash.folder, [held]))), ("trash-two", .found(problem(Trash.folder, [held, inside]))),
            ("trash-clear", .clear(Trash.folder)), ("trash-free", .free(Trash.folder)),
        ]
        return states.map { name, state in let m = FileModel(); m.state = state; return (name, m) }
    }
}

extension PortModel {
    public static func samples() -> [(name: String, model: PortModel)] {
        func holder(_ name: String, _ kind: Blocker.Kind, _ path: String, _ advice: PortAdvice, project: String? = nil, age: TimeInterval = 7300, bundle: String? = nil) -> PortHolder {
            let i = ProcessIdentity(pid: 4242, startSeconds: 1, startMicroseconds: 1, executablePath: path, userID: 501)
            var b = Blocker(id: UUID(), displayName: name, kind: kind, processes: [i], evidence: [], quitTarget: advice == .quit ? i : nil, host: nil, bundlePath: bundle)
            b.project = project
            return PortHolder(blocker: b, advice: advice, startedAt: nil, age: age)
        }
        func report(_ port: UInt16, _ h: [PortHolder], note: String? = nil) -> PortReport { PortReport(port: port, holders: h, availability: .taken, note: note, pids: [4242]) }
        let node = holder("Node", .devTool, "/opt/homebrew/bin/node", .quit, project: "jewellery-app")
        let python = holder("Python", .devTool, "/opt/homebrew/bin/python3", .quit, project: "a-project-with-a-really-long-folder-name")
        let app = holder("Music", .app, "/System/Applications/Music.app/Contents/MacOS/Music", .quit, bundle: "/System/Applications/Music.app")
        let mysql = holder("mysqld", .unknown, "/opt/homebrew/Cellar/mysql/9/bin/mysqld", .brewService("mysql"), age: 950_000)
        let docker = holder("Docker", .app, "/Applications/Docker.app/Contents/MacOS/com.docker.backend", .container, bundle: "/Applications/Docker.app")
        let airPlay = holder("Control Center", .system, "/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter", .airPlay)
        let mine = [report(3000, [node]), report(8000, [python]), report(3306, [mysql]), report(8080, [docker])]
        let short = PortList(mine: mine, system: [report(5000, [airPlay]), report(7000, [airPlay])], isReliable: true)
        let long = PortList(mine: mine + (49152..<49160).map { report($0, [app]) }, system: short.system, isReliable: true)
        let states: [(String, PortState, PortList?)] = [
            ("ports", .idle, short), ("ports-long", .idle, long), ("ports-loading", .idle, nil), ("ports-empty", .idle, PortList(mine: [], system: short.system, isReliable: true)),
            ("ports-failed", .idle, PortList(mine: [], system: [], isReliable: false)), ("ports-typo", .idle, short),
            ("port-checking", .checking(3000), nil), ("port-held", .held(report(3000, [node])), nil), ("port-app", .held(report(49152, [app])), nil),
            ("port-brew", .held(report(3306, [mysql])), nil), ("port-docker", .held(report(8080, [docker])), nil), ("port-airplay", .held(report(5000, [airPlay])), nil),
            ("port-unknown", .held(report(5432, [])), nil), ("port-two", .held(report(8000, [node, python])), nil),
            ("port-restarted", .held(report(3000, [node], note: Sentences.restarted(3000, by: "nodemon"))), nil),
            ("port-waiting", .waiting(report(3000, [node]), for: node, stage: .asked), nil), ("port-waiting-force", .waiting(report(3000, [node]), for: node, stage: .canForce), nil),
            ("port-free", .free(3000), nil), ("port-clearing", .clearing(3000), nil),
        ]
        return states.map { name, state, list in
            let m = PortModel(); m.state = state; m.list = list
            if name == "port-restarted" { m.hasClosedSomething = true }
            if name == "ports-typo" { m.typedError = Sentences.notAPort }
            return (name, m)
        }
    }
}

extension SoundModel {
    public static func samples() -> [(name: String, model: SoundModel)] {
        func maker(_ name: String?, _ kind: SoundMaker.Kind, _ path: String?, age: TimeInterval, playing: Bool = false, quit: Bool = true, app: String? = nil) -> SoundMaker {
            let i = ProcessIdentity(pid: 4242, startSeconds: 1, startMicroseconds: 1, executablePath: path ?? "/x", userID: 501)
            return SoundMaker(id: UUID(), blocker: name.map { Blocker(id: UUID(), displayName: $0, kind: .app, processes: [i], evidence: [], quitTarget: quit ? i : nil, host: nil, bundlePath: path) },
                              kind: kind, isPlaying: playing, age: age, notificationApp: app)
        }
        let music = maker("Music", .player, "/System/Applications/Music.app", age: 0, playing: true), mail = maker("Mail", .notification, "/System/Applications/Mail.app", age: 70, app: "com.apple.mail")
        let finder = maker("Finder", .short, "/System/Library/CoreServices/Finder.app", age: 20, quit: false), unknown = maker(nil, .short, nil, age: 12)
        func report(_ m: [SoundMaker], all: Bool = true, ok: Bool = true) -> SoundReport { SoundReport(makers: m, coversEverything: all, isReliable: ok) }
        let states: [(String, SoundReport?)] = [("sound-usual", report([music, mail])), ("sound-many", report([music, unknown, finder, mail])), ("sound-none", report([])), ("sound-new", report([], all: false)),
                                                ("sound-failed", report([], ok: false)), ("sound-loading", nil)]
        func tab(_ title: String) -> PlayingTab { PlayingTab(id: UUID(), title: title) }
        func browser(_ tabs: [PlayingTab]) -> SoundMaker {
            var m = maker("Google Chrome", .player, "/Applications/Google Chrome.app", age: 0, playing: true)
            m.browser = m.blocker?.quitTarget; m.tabs = tabs
            return m
        }
        let lofi = tab("lofi hip hop radio – beats to relax/study to"), one = browser([lofi]), none = browser([])
        let two = browser([lofi, tab("How magnets really work, explained in twelve minutes")]), five = browser([PlayingTab(id: UUID(), title: "Radio", isPinned: true)] + (1...4).map { PlayingTab(id: UUID(), title: "Lecture \($0)", canMute: $0 != 2) })
        let cards: [(String, SoundState)] = [
            ("tab-permission", .needsPermission(none)), ("tab-permission-again", .needsPermission(none)), ("tab-looking", .looking(none)), ("tab-one", .tabs(one, note: nil)), ("tab-two", .tabs(two, note: nil)), ("tab-many", .tabs(five, note: nil)),
            ("tab-none", .tabs(none, note: nil)), ("tab-open", .tabs(one, note: Labels.couldNotStop(lofi, .close))), ("tab-working", .working(one, .pause)),
            ("tab-paused", .stopped(.paused(lofi))), ("tab-muted", .stopped(.mutedInstead(lofi))), ("tab-closed", .stopped(.closed(lofi))), ("tab-quit", .stopped(.quit("Google Chrome"))),
        ] + (one.blocker.map { [("tab-waiting", .waiting($0, stage: .asked)), ("tab-force", .waiting($0, stage: .canForce))] } ?? [])
        return (states + [("sound-tab", report([one, mail])), ("sound-tabs", report([two, mail]))]).map { name, report in let m = SoundModel(); m.report = report; return (name, m) }
            + cards.map { name, state in let m = SoundModel(); m.report = report([one]); m.state = state; m.hasAsked = name.hasSuffix("again"); return (name, m) }
    }
}

extension SleepModel {
    public static func samples() -> [(name: String, model: SleepModel)] {
        func holder(_ name: String, _ kind: Blocker.Kind, _ path: String, age: TimeInterval, screen: Bool = false, sound: Bool = false, quit: Bool = true, host: String? = nil) -> SleepHolder {
            let i = ProcessIdentity(pid: 4242, startSeconds: 1, startMicroseconds: 1, executablePath: path, userID: 501)
            return SleepHolder(blocker: Blocker(id: UUID(), displayName: name, kind: kind, processes: [i], evidence: [], quitTarget: quit ? i : nil, host: host.map { HostApp(name: $0, identity: i) },
                                                bundlePath: AppPath.outermostApp(in: path)), keepsScreenOn: screen, usesSound: sound, age: age)
        }
        let music = holder("Music", .app, "/System/Applications/Music.app/Contents/MacOS/Music", age: 480, sound: true)
        let long = holder("Photo Booth", .app, "/System/Applications/Photo Booth.app/Contents/MacOS/Photo Booth", age: 506_000, screen: true)
        let tool = holder("caffeinate", .unknown, "/usr/bin/caffeinate", age: 7300, host: "Terminal"), blue = holder("Bluetooth", .system, "/usr/sbin/bluetoothd", age: 9, quit: false)
        func report(_ mine: [SleepHolder], _ system: [SleepHolder] = [], never: Bool = false, ok: Bool = true) -> SleepReport { SleepReport(mine: mine, system: system, neverSleeps: never, isReliable: ok) }
        let usual = report([long, music])
        let states: [(String, SleepState, SleepReport?)] = [
            ("sleep-list", .idle, usual), ("sleep-many", .idle, report([long, tool, music, holder("Podcasts", .app, "/System/Applications/Podcasts.app/x", age: 60)])),
            ("sleep-none", .idle, report([])), ("sleep-system", .idle, report([], [blue])), ("sleep-never", .idle, report([], never: true)), ("sleep-failed", .idle, report([], ok: false)), ("sleep-loading", .idle, nil),
            ("sleep-app", .held(long, note: nil), usual), ("sleep-sound", .held(music, note: nil), usual), ("sleep-tool", .held(tool, note: nil), usual),
            ("sleep-again", .held(long, note: Sentences.sleepAgain("Photo Booth")), usual), ("sleep-waiting", .waiting(long, stage: .mayBeSaving), usual), ("sleep-checking", .checking(long), usual),
            ("sleep-released", .released("Photo Booth", report([])), usual), ("sleep-released-left", .released("Photo Booth", report([music])), usual),
        ]
        return states.map { name, state, report in let m = SleepModel(); m.state = state; m.report = report; return (name, m) }
    }
}

extension FocusModel {
    public static func samples() -> [(name: String, model: FocusModel)] {
        func jump(_ name: String, _ kind: Blocker.Kind, _ path: String, count: Int = 1, age: TimeInterval, typing: Bool = false, quit: Bool = true) -> FocusJump {
            let i = ProcessIdentity(pid: 4242, startSeconds: 1, startMicroseconds: 1, executablePath: path, userID: 501)
            return FocusJump(blocker: Blocker(id: UUID(), displayName: name, kind: kind, processes: [i], evidence: [], quitTarget: quit ? i : nil, host: nil, bundlePath: AppPath.outermostApp(in: path)), count: count, age: age, whileTyping: typing)
        }
        let once = jump("FaceTime", .app, "/System/Applications/FaceTime.app/x", age: 130), often = jump("App Store", .app, "/System/Applications/App Store.app/x", count: 3, age: 20, typing: true)
        let message = jump("A macOS message", .system, "/System/Library/CoreServices/CoreServicesUIAgent.app/x", age: 700, quit: false), typing = jump("Photos", .app, "/System/Applications/Photos.app/x", age: 5, typing: true)
        let states: [(String, FocusState, [FocusJump])] = [
            ("focus-list", .idle, [typing]), ("focus-many", .idle, [often, once, message]), ("focus-once", .shown(once, note: nil), [once]), ("focus-often", .shown(often, note: nil), [often]),
            ("focus-system", .shown(message, note: nil), [message]), ("focus-refused", .shown(often, note: Sentences.couldNotAsk), [often]), ("focus-waiting", .waiting(often, stage: .mayBeSaving), [often]),
            ("focus-force", .waiting(often, stage: .canForce), [often]), ("focus-closed", .closed("App Store"), []),
        ]
        return states.map { name, state, jumps in let m = FocusModel(); m.state = state; m.jumps = jumps; return (name, m) }
    }
}

extension SensorModel {
    public static func samples() -> [(name: String, model: SensorModel)] {
        func use(_ name: String?, _ path: String, _ sensors: [Sensor], age: TimeInterval? = 840, ended: TimeInterval? = nil, kind: Blocker.Kind = .app, quit: Bool = true) -> SensorUse {
            let i = ProcessIdentity(pid: 4242, startSeconds: 1, startMicroseconds: 1, executablePath: path + "/Contents/MacOS/x", userID: 501)
            return SensorUse(id: UUID(), blocker: name.map { Blocker(id: UUID(), displayName: $0, kind: kind, processes: [i], evidence: [], quitTarget: quit ? i : nil, host: nil, bundlePath: path) }, sensors: sensors, age: age, ended: ended)
        }
        func report(_ u: [SensorUse], ok: Bool = true) -> SensorReport { SensorReport(uses: u, isReliable: ok) }
        let call = use("FaceTime", "/System/Applications/FaceTime.app", [.camera, .microphone]), booth = use("Photo Booth", "/System/Applications/Photo Booth.app", [.camera], age: 7300), memo = use("Voice Memos", "/System/Applications/VoiceMemos.app", [.microphone], age: 20)
        let screen = use("QuickTime Player", "/System/Applications/QuickTime Player.app", [.screen], age: 300), system = use("Siri", "/System/Library/CoreServices/Siri.app", [.microphone], age: 4, kind: .system, quit: false), unknown = use(nil, "", [.camera], age: nil)
        let past = use("Photo Booth", "/System/Applications/Photo Booth.app", [.camera], age: nil, ended: 70)
        let usual = report([booth])
        let states: [(String, SensorState, SensorReport?)] = [
            ("sensor-list", .idle, usual), ("sensor-many", .idle, report([call, memo, screen, past])), ("sensor-none", .idle, report([])), ("sensor-ended", .idle, report([past])), ("sensor-nobody-says", .idle, report([unknown])), ("sensor-failed", .idle, report([], ok: false)), ("sensor-loading", .idle, nil),
            ("sensor-camera", .shown(booth, note: nil), usual), ("sensor-call", .shown(call, note: nil), usual), ("sensor-microphone", .shown(memo, note: nil), usual), ("sensor-screen", .shown(screen, note: nil), usual), ("sensor-system", .shown(system, note: nil), usual), ("sensor-unknown", .shown(unknown, note: nil), usual),
            ("sensor-again", .shown(booth, note: Sentences.sensorAgain(booth)), usual), ("sensor-not-sure", .shown(booth, note: Sentences.sensorNotSure(booth)), report([], ok: false)),
        ] + (booth.blocker.map { [("sensor-waiting", .waiting(booth, $0, stage: .asked), usual), ("sensor-force", .waiting(booth, $0, stage: .canForce), usual)] } ?? []) + [
            ("sensor-checking", .checking(booth), usual), ("sensor-released", .released(booth, report([past])), report([])), ("sensor-released-left", .released(booth, report([call])), report([call])),
        ]
        return states.map { name, state, report in let m = SensorModel(); m.state = state; m.report = report; return (name, m) }
    }
}

extension ShortcutModel {
    public static func samples() -> [(name: String, model: ShortcutModel)] {
        func app(_ name: String, _ path: String, kind: Blocker.Kind = .app, quit: Bool = true) -> Blocker {
            let i = ProcessIdentity(pid: 4242, startSeconds: 1, startMicroseconds: 1, executablePath: path + "/Contents/MacOS/x", userID: 501)
            return Blocker(id: UUID(), displayName: name, kind: kind, processes: [i], evidence: [], quitTarget: quit ? i : nil, host: nil, bundlePath: path)
        }
        let safari = app("Safari", "/Applications/Safari.app"), notes = app("Notes", "/System/Applications/Notes.app"), terminal = app("Terminal", "/System/Applications/Utilities/Terminal.app")
        let window = app("A macOS password window", "/System/Library/CoreServices/x.app", kind: .system, quit: false)
        func stuck(_ h: SecureHolder, _ note: String? = nil) -> ShortcutState { .shown(.stuck(h), note: note) }
        let states: [(String, ShortcutState, SecureHolder?)] = [
            ("idle-shortcut", .idle, .app(notes)), ("idle-shortcut-unnamed", .idle, .unnamed),
            ("shortcut-looking", .looking(after: nil), nil), ("shortcut-looking-after", .looking(after: "Notes"), nil), ("shortcut-free", .shown(.free, note: nil), nil),
            ("shortcut-was-in-front", .shown(.inFront(safari, stillOn: false), note: nil), nil), ("shortcut-terminal", .shown(.inFront(terminal, stillOn: false), note: nil), nil), ("shortcut-in-front", .shown(.inFront(safari, stillOn: true), note: nil), nil),
            ("shortcut-stuck", stuck(.app(notes)), .app(notes)), ("shortcut-stuck-terminal", stuck(.app(terminal)), .app(terminal)), ("shortcut-stuck-system", stuck(.app(window)), .app(window)), ("shortcut-lock", stuck(.lockScreen), .lockScreen), ("shortcut-gone", stuck(.gone), .gone), ("shortcut-unnamed", stuck(.unnamed), .unnamed),
            ("shortcut-other", stuck(.app(safari), Sentences.shortcutsStillBlocked("Notes")), .app(safari)), ("shortcut-refused", stuck(.app(notes), Sentences.couldNotAsk), .app(notes)),
            ("shortcut-waiting", .waiting(notes, stage: .asked), .app(notes)), ("shortcut-waiting-show", .waiting(notes, stage: .mayBeSaving), .app(notes)), ("shortcut-force", .waiting(notes, stage: .canForce), .app(notes)), ("shortcut-checking", .checking(notes), nil),
            ("shortcut-released", .released("Notes"), nil), ("shortcut-released-alone", .released(nil), nil),
        ]
        return states.map { name, state, stuck in let m = ShortcutModel(); m.state = state; m.stuck = stuck; return (name, m) }
    }
}

extension NetModel {
    public static func samples() -> [(name: String, model: NetModel)] {
        func app(_ name: String, _ path: String, kind: Blocker.Kind = .app, quit: Bool = true) -> Blocker {
            let i = ProcessIdentity(pid: 4242, startSeconds: 1, startMicroseconds: 1, executablePath: path + "/Contents/MacOS/x", userID: 501)
            return Blocker(id: UUID(), displayName: name, kind: kind, processes: [i], evidence: [], quitTarget: quit ? i : nil, host: nil, bundlePath: kind == .app ? path : nil)
        }
        func use(_ b: Blocker?, _ down: Double, _ up: Double, _ service: NetService? = nil) -> NetUse { NetUse(id: UUID(), blocker: b, service: service, down: down, up: up) }
        func part(_ service: NetService?, _ down: Double, _ up: Double, name: String = "") -> NetUse { use(app(name, "/usr/libexec/x", kind: .system, quit: false), down, up, service) }
        func report(_ uses: [NetUse], ok: Bool = true, vpn: Bool = false) -> NetReport { NetReport(uses: uses, isReliable: ok, hasVPN: vpn) }
        let safari = use(app("Safari", "/Applications/Safari.app"), 4_200_000, 61_000), music = use(app("Music", "/System/Applications/Music.app"), 310_000, 4000), photos = use(app("Photos", "/System/Applications/Photos.app"), 3000, 220_000)
        let node = use(app("Node", "/opt/node", kind: .devTool), 90_000, 30_000), cloud = part(.iCloud, 60_000, 820_000), mail = use(app("Mail", "/System/Applications/Mail.app"), 3_600_000, 20_000)
        let usual = report([safari, cloud, music, photos, node])
        func shown(_ r: NetReport, _ u: NetUse? = nil, _ note: String? = nil) -> NetState { .shown(r, u, note: note) }
        let states: [(String, NetState)] = [
            ("net-measuring", .measuring(after: nil)), ("net-leader", shown(usual)), ("net-alone", shown(report([safari]))), ("net-old", shown(report([safari, music]).aged)), ("net-both", shown(report([safari, mail, music]))),
            ("net-quiet", shown(report([]))), ("net-failed", shown(report([], ok: false))), ("net-vpn", shown(report([use(app("Cloudflare WARP", "/Applications/Cloudflare WARP.app"), 4_600_000, 70_000), safari, music], vpn: true))), ("net-one", shown(usual, music)), ("net-tool", shown(usual, node)),
            ("net-icloud", shown(report([cloud, music]))), ("net-update", shown(report([part(.update, 9_100_000, 40_000)]))), ("net-backup", shown(report([part(.timeMachine, 20_000, 31_000_000)]))), ("net-download", shown(report([part(.downloads, 12_400_000, 30_000), music]))),
            ("net-system", shown(report([part(nil, 300_000, 2000, name: "mDNSResponder")]))), ("net-core", shown(report([part(.core, 48_000_000, 300_000), music]))), ("net-gone", shown(report([use(nil, 2_000_000, 1000), music]))),
            ("net-waiting", .waiting(usual, safari, safari.blocker!, stage: .asked)), ("net-waiting-show", .waiting(usual, safari, safari.blocker!, stage: .mayBeSaving)), ("net-force", .waiting(usual, safari, safari.blocker!, stage: .canForce)),
            ("net-measuring-after", .measuring(after: safari)), ("net-again", shown(usual, safari, Sentences.netAgain("Safari"))), ("net-refused", shown(usual.aged, safari, Sentences.couldNotAsk)),
            ("net-released", .released("Safari", report([music, photos]))), ("net-released-quiet", .released("Safari", report([]))),
        ]
        return states.map { name, state in let m = NetModel(); m.state = state; return (name, m) }
    }
}

extension HeatModel {
    public static func samples() -> [(name: String, model: HeatModel)] {
        func app(_ name: String, _ path: String, kind: Blocker.Kind = .app) -> Blocker {
            let i = ProcessIdentity(pid: 4242, startSeconds: 1, startMicroseconds: 1, executablePath: path + "/Contents/MacOS/x", userID: 501)
            return Blocker(id: UUID(), displayName: name, kind: kind, processes: [i], evidence: [], quitTarget: kind == .system ? nil : i, host: nil, bundlePath: kind == .app ? path : nil)
        }
        func use(_ b: Blocker?, _ cores: Double, _ service: HeatService? = nil) -> HeatUse { HeatUse(id: UUID(), blocker: b, service: service, cores: cores, share: cores / 10) }
        func part(_ service: HeatService?, _ cores: Double, name: String = "macOS") -> HeatUse { use(app(name, "/usr/libexec/x", kind: .system), cores, service) }
        func report(_ uses: [HeatUse], busy: Double? = nil, hot: Bool = false) -> HeatReport {
            let seen = uses.reduce(0) { $0 + $1.cores }
            return HeatReport(uses, busy: busy ?? seen / 10, seen: seen, processors: 10, warmth: hot ? .hot : .normal)
        }
        let chrome = use(app("Google Chrome", "/Applications/Google Chrome.app"), 3.4), photos = use(app("Photos", "/System/Applications/Photos.app"), 0.6), music = use(app("Music", "/System/Applications/Music.app"), 0.3)
        let call = use(app("FaceTime", "/System/Applications/FaceTime.app"), 2.8), node = use(app("Node", "/opt/node", kind: .devTool), 2.1)
        let small = [use(app("Safari", "/Applications/Safari.app"), 0.45), use(app("Mail", "/System/Applications/Mail.app"), 0.4), part(.screen, 0.4)]
        let usual = report([chrome, photos, music])
        func shown(_ r: HeatReport, _ u: HeatUse? = nil, _ note: String? = nil) -> HeatState { .shown(r, u, note: note) }
        let states: [(String, HeatState)] = [
            ("heat-measuring", .measuring(after: nil)), ("heat-leader", shown(usual)), ("heat-hot", shown(report([chrome, photos, music], hot: true))), ("heat-alone", shown(report([chrome]))), ("heat-old", shown(usual.aged)), ("heat-both", shown(report([chrome, call, music]))),
            ("heat-quiet", shown(report([]))), ("heat-hot-quiet", shown(report([], hot: true))), ("heat-hidden", shown(report([photos, music], busy: 0.63))), ("heat-spread", shown(report(small, busy: 0.2))), ("heat-failed", shown(.failed)),
            ("heat-core", shown(report([part(.core, 4.2), music], hot: true))), ("heat-screen", shown(report([part(.screen, 1.6), music]))), ("heat-spotlight", shown(report([part(.spotlight, 2.2), photos]))), ("heat-photos", shown(report([part(.photos, 2.4)]))), ("heat-backup", shown(report([part(.timeMachine, 1.2)], busy: 0.16))),
            ("heat-system", shown(report([part(nil, 1.1, name: "logd")], busy: 0.16))), ("heat-tool", shown(report([node, music]))), ("heat-gone", shown(report([use(nil, 1.4), music]))), ("heat-one", shown(usual, photos)),
            ("heat-waiting", .waiting(usual, chrome, chrome.blocker!, stage: .asked)), ("heat-waiting-show", .waiting(usual, chrome, chrome.blocker!, stage: .mayBeSaving)), ("heat-force", .waiting(usual, chrome, chrome.blocker!, stage: .canForce)),
            ("heat-measuring-after", .measuring(after: chrome)), ("heat-again", shown(usual, chrome, Sentences.heatAgain("Google Chrome"))), ("heat-again-calm", shown(usual, use(chrome.blocker, 0.02), Sentences.heatAgain("Google Chrome"))), ("heat-refused", shown(usual.aged, chrome, Sentences.couldNotAsk)),
            ("heat-released", .released("Google Chrome", report([photos, music]))), ("heat-released-quiet", .released("Google Chrome", report([]))),
        ]
        return states.map { name, state in let m = HeatModel(); m.state = state; return (name, m) }
    }
}

extension MemoryModel {
    public static func samples() -> [(name: String, model: MemoryModel)] {
        func app(_ name: String, _ path: String, kind: Blocker.Kind = .app) -> Blocker {
            let i = ProcessIdentity(pid: 4242, startSeconds: 1, startMicroseconds: 1, executablePath: path + "/Contents/MacOS/x", userID: 501)
            return Blocker(id: UUID(), displayName: name, kind: kind, processes: [i], evidence: [], quitTarget: kind == .system ? nil : i, host: nil, bundlePath: kind == .app ? path : nil)
        }
        func use(_ b: Blocker?, _ gb: Double, _ service: HeatService? = nil) -> MemoryUse { MemoryUse(id: UUID(), blocker: b, service: service, bytes: gb * 1_073_741_824) }
        func shown(_ r: MemoryReport, _ u: MemoryUse? = nil, _ note: String? = nil) -> MemoryState { .shown(r, u, note: note) }
        let chrome = use(app("Google Chrome", "/Applications/Google Chrome.app"), 4.6), photos = use(app("Photos", "/System/Applications/Photos.app"), 1.9), music = use(app("Music", "/System/Applications/Music.app"), 0.4)
        let screen = use(app("WindowServer", "/usr/libexec/x", kind: .system), 0.6, .screen), node = use(app("Node", "/opt/node", kind: .devTool), 1.2), usual = MemoryReport(.warning, [chrome, photos, screen]), full = MemoryReport(.critical, [chrome, photos, node])
        let states: [(String, MemoryState)] = [
            ("memory-measuring", .measuring(after: nil)), ("memory-fine", shown(MemoryReport(.normal))), ("memory-fine-swap", shown(MemoryReport(.normal, swap: 1_398_000_000))), ("memory-fine-old", shown(MemoryReport(.normal).aged)),
            ("memory-high", shown(usual)), ("memory-full", shown(full)), ("memory-old", shown(usual.aged)), ("memory-no-list", shown(MemoryReport(.critical))), ("memory-failed", shown(MemoryReport(nil))),
            ("memory-one", shown(usual, chrome)), ("memory-system", shown(usual, screen)), ("memory-tool", shown(full, node)), ("memory-gone", shown(MemoryReport(.warning, [use(nil, 2), photos]))),
            ("memory-waiting", .waiting(usual, chrome, chrome.blocker!, stage: .asked)), ("memory-waiting-show", .waiting(usual, chrome, chrome.blocker!, stage: .mayBeSaving)), ("memory-force", .waiting(usual, chrome, chrome.blocker!, stage: .canForce)),
            ("memory-measuring-after", .measuring(after: chrome)), ("memory-again", shown(usual, chrome, Sentences.heatAgain("Google Chrome"))), ("memory-refused", shown(usual.aged, chrome, Sentences.couldNotAsk)),
            ("memory-not-enough", shown(MemoryReport(.warning, [photos, screen, music]), nil, Sentences.memoryClosed("Google Chrome", from: .warning, to: .warning))), ("memory-helped", shown(MemoryReport(.warning, [photos, screen, music]), nil, Sentences.memoryClosed("Google Chrome", from: .critical, to: .warning))),
            ("memory-closed-failed", shown(MemoryReport(nil), nil, Sentences.memoryClosed("Google Chrome", from: .warning, to: nil))), ("memory-released", .released("Google Chrome", MemoryReport(.normal))),
        ]
        return states.map { name, state in let m = MemoryModel(); m.state = state; return (name, m) }
    }
}

extension HiddenModel {
    public static func samples() -> [(name: String, model: HiddenModel)] {
        func app(_ name: String, _ path: String, age: TimeInterval, invisible: Bool = false) -> HiddenApp {
            let i = ProcessIdentity(pid: 4242, startSeconds: 1, startMicroseconds: 1, executablePath: "\(path)/Contents/MacOS/\(name)", userID: 501)
            return HiddenApp(blocker: Blocker(id: UUID(), displayName: invisible ? ProcessNames.invisible(name) : name, kind: .app, processes: [i], evidence: [], quitTarget: i, host: nil, bundlePath: path, isInvisible: invisible), age: age)
        }
        let chrome = "/Applications/Google Chrome.app"
        let copy = app("Google Chrome", chrome, age: 70_600, invisible: true), normal = app("Google Chrome", chrome, age: 56_700), player = app("QuickTime Player", "/System/Applications/QuickTime Player.app", age: 1500)
        func report(_ apps: [HiddenApp], ok: Bool = true) -> HiddenReport { HiddenReport(apps: apps, isReliable: ok) }
        let ended = [("Preview", "/System/Applications/Preview.app"), ("QuickTime Player", "/System/Applications/QuickTime Player.app"), ("Safari", "/Applications/Safari.app")].enumerated().map { EndedApp(pid: pid_t(4300 + $0), name: $1.0, bundlePath: $1.1, openedAt: nil) }
        let usual = report([copy, normal, player])
        let states: [(String, HiddenState, HiddenReport?)] = [
            ("hidden-list", .idle, usual), ("hidden-many", .idle, report([copy, normal, player] + (1...6).map { app("Music", "/System/Applications/Music.app", age: Double($0) * 400) })), ("hidden-none", .idle, report([])), ("hidden-ended", .idle, HiddenReport(apps: [], isReliable: true, ended: ended)), ("hidden-list-ended", .idle, HiddenReport(apps: [copy, normal], isReliable: true, ended: [ended[0]])), ("hidden-failed", .idle, report([], ok: false)), ("hidden-loading", .idle, nil),
            ("hidden-copy", .shown(copy, note: nil), usual), ("hidden-window", .shown(player, note: nil), usual), ("hidden-again", .shown(app("Google Chrome", chrome, age: 3, invisible: true), note: Sentences.hiddenAgain(copy.blocker.displayName)), usual),
            ("hidden-waiting", .waiting(copy, stage: .asked), usual), ("hidden-slow", .waiting(copy, stage: .mayBeSaving), usual), ("hidden-force", .waiting(copy, stage: .canForce), usual), ("hidden-closed", .closed(copy.blocker.displayName), report([normal, player])),
        ]
        return states.map { name, state, report in let m = HiddenModel(); m.state = state; m.report = report; if name == "hidden-list-ended" { m.stubborn = [ended[0]] }; return (name, m) }
    }
}
#endif
