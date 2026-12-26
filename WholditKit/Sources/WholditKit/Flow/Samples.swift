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
        let usb = volume("SANDISK 64")
        let preview = blocker("Preview", .app, "/System/Applications/Preview.app/Contents/MacOS/Preview", [.openFile("/Volumes/SANDISK 64/Notes.pdf")], bundle: "/System/Applications/Preview.app")
        let shell = blocker("zsh", .shell, "/bin/zsh", [.workingFolder("/Volumes/SANDISK 64/Projects")], quit: false, host: HostApp(name: "Terminal", identity: id(1, "/x")))
        let spotlight = blocker("Spotlight", .system, "/System/Library/mds", [], quit: false)
        let long = blocker("Node", .devTool, "/opt/homebrew/bin/node", [.openFile("/Volumes/SANDISK 64/a very long file name that keeps going नमस्ते दुनिया and does not stop.mp4"), .openFile("/b")])
        func problem(_ b: [Blocker], _ c: Completeness = .complete, note: String? = nil) -> DriveProblem { DriveProblem(volume: usb, stuckName: usb.name, blockers: b, completeness: c, note: note) }
        let states: [(String, DriveState)] = [
            ("idle", .idle), ("idle-empty", .idle), ("confirming", .confirming(usb, others: ["Backup", "Photos"])), ("inspecting", .inspecting(usb)),
            ("blocked", .blocked(problem([preview]))), ("blocked-many", .blocked(problem([preview, shell, spotlight, long], .partial("it took too long")))),
            ("unknown", .blocked(problem([], .blockedButUnknown))), ("changed", .blocked(problem([preview], note: Sentences.changedWhileLooking))),
            ("waiting", .waiting(problem([preview]), for: preview, stage: .asked)), ("waiting-save", .waiting(problem([preview]), for: preview, stage: .mayBeSaving)),
            ("waiting-force", .waiting(problem([preview]), for: preview, stage: .canForce)), ("done", .done(["SANDISK 64"])), ("done-two", .done(["Photos", "Backup"])),
            ("failed", .failed(Sentences.vanished("SANDISK 64"))),
        ]
        return states.map { name, state in
            let m = DriveModel(); m.state = state
            if name != "idle-empty" { m.drives = [usb, volume("A drive with a really long name for testing"), volume("Photos")]; m.companions = [m.drives[2].id: ["Backup"]] }
            return (name, m)
        }
    }
}
#endif
