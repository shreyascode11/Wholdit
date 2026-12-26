import Foundation
import Testing
@testable import WholditKit

@Suite(.timeLimit(.minutes(1))) @MainActor struct TrashTests {
    @Test func knowsWhatIsInTheTrash() {
        func isIn(_ path: String) -> Bool { Trash.contains(path, home: "/Users/user", user: 501) }
        for path in ["/Users/user/.Trash/a b.pdf", "/Users/user/.Trash/Old/deep/नोट.txt", "/System/Volumes/Data/Users/user/.Trash/a", "/Volumes/USB STICK/.Trashes/501/a.mp4",
                     "/Users/user/Library/Mobile Documents/com~apple~CloudDocs/.Trash/a.pages"] { #expect(isIn(path), "\(path)") }
        for path in ["/Users/user/.Trash", "/Users/user/.Trash/../Documents/a", "/Users/other/.Trash/a", "/Users/user/Documents/.Trash/a", "/Volumes/USB/.Trashes/502/a", "/Volumes/USB/.Trashes/501", "/Volumes/USB/x/.Trashes/501/a", ""] {
            #expect(!isIn(path), "\(path)")
        }
    }
    @Test func hasTheNameThatFinderUses() {
        for (language, name) in [("en", "Trash"), ("en_CA", "Trash"), ("en_IN", "Bin"), ("en_GB", "Bin"), ("en_AU", "Bin"), ("hi", "Trash"), (nil, "Trash")] { #expect(Trash.name(for: language) == name) }
    }
    /// lsof can't be pointed at the Trash, so it lists everything, and only the Trash may be left.
    @Test func keepsOnlyFilesInTheTrash() async {
        let trash = Trash.folder.path
        func scanner(_ outcome: CommandOutput.Outcome) -> LsofScanner {
            LsofScanner(runner: FakeRunner { tool, arguments in
                #expect(tool.path == "/usr/sbin/lsof"); #expect(arguments.suffix(2) == ["-u", String(getuid())])
                let text = "p10\0cPreview\0Luser\0\nf3\0ar\0n/Users/x/Documents/private.pdf\0\nf4\0ar\0n\(trash)/Notes नोट.pdf\0\np11\0cTail\0Luser\0\nf3\0ar\0n/tmp/x\0\n"
                return CommandOutput(outcome: outcome, stdout: Data(text.utf8), stderr: Data())
            })
        }
        let r = await scanner(.exited(0)).trash()
        #expect(r.processes.map(\.pid) == [10]); #expect(r.processes.flatMap(\.files).map(\.name) == ["\(trash)/Notes नोट.pdf"]); #expect(r.status == .finished)
        #expect(await scanner(.timedOut).trash().status == .timedOut)
    }

    let held = ScanResult(processes: [OpenFileProcess(pid: 50, command: "VLC", user: "user", files: [OpenFile(descriptor: .open("3"), access: "r", name: Trash.folder.path + "/a.mp4")])], status: .finished)
    let none = ScanResult(processes: [], status: .finished)

    @Test func namesTheAppThenSaysToEmptyIt() async throws {
        let t = FileModelTests(), m = t.model([held, none]); m.checkTrash(); try await t.settle(m)
        let p = try #require(m.state.problem)
        #expect(Labels.headline(p) == "VLC is using something in the \(Trash.name)"); #expect(p.findings.map(Labels.explain) == ["VLC has `a.mp4` open."])
        guard case .quit(let vlc)? = p.findings.first?.remedy else { Issue.record("\(m.state)"); return }
        m.quit(vlc); try await t.settle(m) { if case .free = $0 { true } else { false } }
        #expect(Labels.announcement(m.state) == "It's free. Try emptying the \(Trash.name) now.")
    }
    /// A locked file can't be seen from outside, so this must not sound like "everything is fine".
    @Test func nothingOpenIsNotTheWholeAnswer() async throws {
        let t = FileModelTests(), m = t.model([none]); m.checkTrash(); try await t.settle(m)
        guard case .clear(let url) = m.state else { Issue.record("\(m.state)"); return }
        #expect(Labels.nothingFoundHeadline(url) == "Nothing in the \(Trash.name) is open"); #expect(Labels.nothingFoundText(url).contains("doesn't let me look inside")); #expect(m.state.mood == .idle)
        let slow = t.model([ScanResult(processes: [], status: .timedOut)]); slow.checkTrash(); try await t.settle(slow)
        #expect(try Labels.headline(#require(slow.state.problem)) == "No answer for the \(Trash.name) yet")
    }
}
