import Foundation
import Testing
@testable import WholditKit

/// The headline names the holder, and the line under it says something new.
@MainActor struct CardTextTests {
    func blocker(_ name: String, _ evidence: [Evidence], _ kind: Blocker.Kind = .app, quit: Bool = true, host: String? = nil) -> Blocker {
        let i = identity("/x")
        return Blocker(id: UUID(), displayName: name, kind: kind, processes: [i], evidence: evidence, quitTarget: quit ? i : nil, host: host.map { HostApp(name: $0, identity: i) }, bundlePath: nil)
    }
    let usb = Volume(url: URL(fileURLWithPath: "/Volumes/USB"), name: "USB", disk: "disk9", isInternal: false, isRoot: false, isVisible: true)
    func drive(_ b: [Blocker], _ c: Completeness = .complete, others: [String] = []) -> DriveProblem { DriveProblem(volume: usb, stuckName: "USB", blockers: b, completeness: c, others: others) }
    func file(_ name: String, _ r: Reason, _ c: Completeness = .complete) -> FileProblem { FileProblem(url: URL(fileURLWithPath: "/a/\(name)"), findings: [Finding(reason: r, remedy: .explainOnly)], completeness: c) }
    func port(_ b: Blocker?, _ advice: PortAdvice = .quit, _ project: String? = nil) -> PortReport {
        var b = b; b?.project = project
        return PortReport(port: 3000, holders: b.map { [PortHolder(blocker: $0, advice: advice, startedAt: nil, age: 7300)] } ?? [], availability: .taken, pids: [])
    }

    @Test func aDrive() {
        let vlc = blocker("VLC", [.openFile("/Volumes/USB/lecture.mp4")])
        #expect(Labels.headline(drive([vlc])) == "VLC is holding USB"); #expect(Labels.line(drive([vlc])) == "It has `lecture.mp4` open.")
        #expect(Labels.line(drive([blocker("VLC", [.openFile("/a.mp4"), .openFile("/b"), .openFile("/c")])], others: ["Photos"])) == "It has `a.mp4` and 2 more open. Also ejects Photos.")
        #expect(Labels.line(drive([blocker("VLC", [])])) == "I can't see which file it has open.")
        #expect(Labels.line(drive([blocker("VLC", [.openFile("/a.mp4")], quit: false)])) == "It has `a.mp4` open. Close it yourself, then try again.")
        #expect(Labels.line(drive([vlc, vlc])) == nil, "the list says it"); #expect(Labels.line(drive([], .blockedButUnknown))?.contains("won't show me what") == true)
        #expect(Labels.line(drive([blocker("zsh", [.workingFolder("/Volumes/USB/Projects")], .shell, quit: false, host: "Terminal")])) == "A Terminal window is inside `Projects`. Close it, or type `cd ~` there.")
    }
    @Test func aFile() {
        let locked = file("Notes.pdf", .locked(itself: .file, inside: 0))
        #expect(Labels.headline(locked) == "“Notes.pdf” is locked"); #expect(Labels.line(locked) == "A locked file can't be deleted.")
        let inside = file("Work", .locked(itself: .folder, inside: 12), .partial("it took too long"))
        #expect(Labels.headline(inside) == "“Work” won't delete"); #expect(Labels.line(inside) == "This folder and 12 things inside it are locked. There may be more. I only checked part of it: it took too long.")
        let open = file("Notes.pdf", .heldBy(blocker("Preview", [.openFile("/a/Notes.pdf")])))
        #expect(Labels.headline(open) == "Preview is using Notes.pdf"); #expect(Labels.line(open) == "Once it has closed, try deleting the file again.")
        #expect(Labels.line(file("Work", .heldBy(blocker("Preview", [.openFile("/a/Work/Notes.pdf")])))) == "It has `Notes.pdf` open.")
        #expect(Labels.line(file("Demo.app", .heldBy(blocker("Demo", [.isRunning])))) == "An app can't be deleted while it's open.")
    }
    @Test func aPort() {
        let node = port(blocker("Node", [], .devTool), .quit, "jewellery-app")
        #expect(Labels.portHeadline(node) == "Node is using port 3000"); #expect(Labels.line(node) == "From `jewellery-app`, running for 2 hours.")
        #expect(Labels.line(port(blocker("Music", []))) == "To free the port, the whole app has to quit.")
        let docker = port(blocker("Docker", [], .unknown, quit: false), .container)
        #expect(Labels.portHeadline(docker) == "A container is using port 3000"); #expect(Labels.line(docker)?.hasPrefix("Stop it in ") == true)
        #expect(Labels.portHeadline(port(nil)) == "Port 3000 is in use"); #expect(Labels.line(port(nil)) == "macOS won't show me what is using it. Restarting your Mac may free it.")
    }
    #if DEBUG
    /// Never the same sentence twice.
    @Test func theLineNeverRepeatsTheHeadline() {
        for (name, h, l) in DriveModel.samples().compactMap({ s in s.model.state.problem.map { (s.name, Labels.headline($0), Labels.line($0)) } })
            + FileModel.samples().compactMap({ s in s.model.state.problem.map { (s.name, Labels.headline($0), Labels.line($0)) } })
            + PortModel.samples().compactMap({ s in s.model.state.report.map { (s.name, Labels.portHeadline($0), Labels.line($0)) } }) {
            #expect(l?.contains(h) != true, "\(name)")
        }
    }
    #endif
}
