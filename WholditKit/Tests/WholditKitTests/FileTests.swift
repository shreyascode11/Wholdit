import Darwin
import Foundation
import os
import Testing
@testable import WholditKit

/// A folder of its own for each test, removed afterwards even when things in it are locked.
final class Sandbox: @unchecked Sendable {
    let url: URL
    init() throws {
        // The real path, because lsof prints /private/var and not /var.
        url = URL(fileURLWithPath: String(cString: realpath(NSTemporaryDirectory(), nil)!)).appendingPathComponent("wholdit-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    }
    deinit {
        let all = [url.path] + (FileManager.default.subpaths(atPath: url.path) ?? []).map { "\(url.path)/\($0)" }
        for p in all { if let none = acl_init(1) { acl_set_link_np(p, ACL_TYPE_EXTENDED, none); acl_free(UnsafeMutableRawPointer(none)) }; var s = stat(); if lstat(p, &s) == 0 { _ = lchflags(p, 0); if s.st_mode & S_IFMT == S_IFDIR { chmod(p, 0o700) } } }
        try? FileManager.default.removeItem(at: url)
    }
    func file(_ name: String, locked: Bool = false) -> URL {
        let f = url.appendingPathComponent(name)
        FileManager.default.createFile(atPath: f.path, contents: Data("x".utf8))
        if locked { lock(f) }
        return f
    }
    func folder(_ name: String) throws -> URL { let f = url.appendingPathComponent(name); try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true); return f }
    func lock(_ f: URL, _ flags: Int32 = UF_IMMUTABLE) { #expect(lchflags(f.path, UInt32(flags)) == 0) }
}
func flags(_ f: URL) -> UInt32 { var s = stat(); return lstat(f.path, &s) == 0 ? s.st_flags : .max }

@Suite(.timeLimit(.minutes(1))) struct FileInspectorTests {
    let preview = "/System/Applications/Preview.app"
    func inspector(_ rows: [OpenFileProcess] = [], status: ScanStatus = .finished, tree: TreeWalk = TreeWalk(), apps: [pid_t: AppInfo]? = nil) -> FileInspector {
        let apps = FakeApps(apps ?? [50: AppInfo(name: "Preview", bundlePath: preview, isRegular: true)])
        let resolver = ProcessResolver(processes: FakeProcesses([snap("\(preview)/Contents/MacOS/Preview", pid: 50), snap("/Applications/X.app/Contents/MacOS/X", pid: 60)]),
                                       apps: apps, guard: ProcessGuard(userID: 501, ownPID: 999))
        return FileInspector(scanner: FakeScanner(result: ScanResult(processes: rows, status: status)), resolver: resolver, apps: apps, tree: tree)
    }
    func holds(_ f: URL) -> OpenFileProcess { OpenFileProcess(pid: 50, command: "Preview", user: "user", files: [OpenFile(descriptor: .open("3"), access: "r", name: f.path)]) }
    func say(_ d: Diagnosis) -> [String] { d.findings.map(Sentences.describe) }
    func canFix(_ d: Diagnosis) -> [Bool] { d.findings.map { if case .explainOnly = $0.remedy { false } else { true } } }

    @Test func aFreeFileHasNoFindings() async throws {
        let box = try Sandbox(); let d = await inspector().inspect(box.file("a.txt"))
        #expect(d.findings.isEmpty); #expect(d.completeness == .complete)
    }
    @Test func aLockedFileIsLockedNotInUse() async throws {
        let box = try Sandbox(); let d = await inspector().inspect(box.file("a.txt", locked: true))
        #expect(say(d) == ["This file is locked."]); #expect(canFix(d) == [true])
    }
    @Test func lockedAndOpenShowsBothWithTheLockFirst() async throws {
        let box = try Sandbox(); let f = box.file("a.txt", locked: true)
        #expect(say(await inspector([holds(f)]).inspect(f)) == ["This file is locked.", "Preview has `a.txt` open."])
    }
    @Test func aLockedFolderAroundItIsTheReason() async throws {
        let box = try Sandbox(); let dir = try box.folder("Projects"); let f = dir.appendingPathComponent("a.txt")
        FileManager.default.createFile(atPath: f.path, contents: nil); box.lock(dir)
        let d = await inspector().inspect(f)
        #expect(say(d) == ["The folder it's in, `Projects`, is locked. That protects everything in it."])
        guard case .unlock(let items) = d.findings[0].remedy else { Issue.record("\(d)"); return }
        #expect(items.map(\.path) == [dir.path])
    }
    @Test func noPermissionIsAboutTheFolderNotTheFile() async throws {
        let box = try Sandbox(); let dir = try box.folder("shared"); let f = dir.appendingPathComponent("a.txt")
        FileManager.default.createFile(atPath: f.path, contents: nil); chmod(dir.path, 0o500)
        let d = await inspector().inspect(f)
        #expect(say(d) == ["You don't have permission to delete things from `shared`."]); #expect(canFix(d) == [false])
        let readOnlyFile = box.file("b.txt"); chmod(readOnlyFile.path, 0) // deleting this works
        #expect(await inspector().inspect(readOnlyFile).findings.isEmpty)
    }
    @Test func accessRulesAreBlamedOnlyWhenTheyBlockDeleting() async throws {
        let box = try Sandbox(); let f = box.file("a.txt"), g = box.file("b.txt")
        for (rule, file) in [("everyone deny delete", f), ("everyone deny write", g)] {
            _ = try await CommandRunner().run(URL(fileURLWithPath: "/bin/chmod"), ["+a", rule, file.path], timeout: .seconds(5))
        }
        #expect(say(await inspector().inspect(f)) == ["An access rule on this file blocks deleting it."])
        #expect(await inspector().inspect(g).findings.isEmpty)
    }
    @Test func accessRulesOfOthersDontCount() {
        func deny(_ lines: String...) -> Bool { AccessRules.denyDelete(text: (["!#acl 1"] + lines).joined(separator: "\n") + "\n", user: 501, groups: [20, 12]) }
        let id = "ABCDEFAB-CDEF-ABCD-EFAB-CDEF0000000C"
        #expect(deny("group:\(id):everyone:12:deny:delete")); #expect(deny("user:\(id):me:501:deny,inherited:write,delete"))
        #expect(!deny("user:\(id):other:502:deny:delete")); #expect(!deny("group:\(id):admin:80:deny:delete"))
        #expect(!deny("group:\(id):everyone:12:deny:delete_child")); #expect(!deny("user:\(id):me:501:allow:delete", "group:\(id):everyone:12:deny:delete"))
    }
    @Test func ownGroupsAreReallyRead() { let g = AccessRules.ownGroups(); #expect(g.contains(getegid())); #expect(Set(g).count > 2); #expect(!g.dropLast(2).allSatisfy { $0 == 0 }) }
    @Test func anUnknownReasonIsNotGuessed() async throws {
        let box = try Sandbox(); let f = box.file("log.txt"); box.lock(f, UF_APPEND)
        let d = await inspector().inspect(f)
        #expect(say(d) == ["macOS won't let you delete this, and I can't tell why."]); #expect(canFix(d) == [false])
    }
    @Test(arguments: ["/usr/bin/true", "/System/Library", "/bin/ls"]) func systemFilesGetNoButton(path: String) async {
        let d = await inspector([holds(URL(fileURLWithPath: path))]).inspect(URL(fileURLWithPath: path))
        #expect(say(d) == ["macOS protects this, so it can't be deleted."]); #expect(canFix(d) == [false])
    }
    @Test func aMissingFileIsMissing() async throws {
        let box = try Sandbox(); #expect(say(await inspector().inspect(box.url.appendingPathComponent("gone"))) == ["There's nothing at that location."])
    }
    @Test func readOnlyDrivesAndSharedFolders() throws {
        let box = try Sandbox(); var facts = try ItemFacts.read(box.file("a.txt"))
        facts.isReadOnlyDrive = true; facts.flags = UInt32(UF_IMMUTABLE)
        guard case .readOnlyVolume = facts.finalReason else { Issue.record("\(facts)"); return }
        facts.isReadOnlyDrive = false; facts.flags = 0; facts.mayDelete = false; facts.folderIsSticky = true; facts.owner = 0; facts.folderOwner = 0
        #expect(facts.otherFindings.map(Sentences.describe) == ["It belongs to another user, and only they can delete it from `\(box.url.lastPathComponent)`."])
        facts.mayDelete = true; #expect(facts.otherFindings.isEmpty) // macOS decides, not our rules
    }
    @Test func someoneElsesLockCantBeRemoved() async throws {
        let box = try Sandbox(); var facts = try ItemFacts.read(box.file("a.txt"))
        facts.mayDelete = false; facts.folderFlags = UInt32(UF_IMMUTABLE); facts.folderOwner = 0
        guard case .explainOnly = facts.otherFindings[0].remedy else { Issue.record("\(facts)"); return }
    }
    @Test func aShortcutIsNotBlamedForItsOriginal() async throws {
        let box = try Sandbox(); let f = box.file("a.txt", locked: true), link = box.url.appendingPathComponent("link")
        symlink(f.path, link.path)
        #expect(await inspector([holds(f)]).inspect(link).findings.isEmpty)
    }
    @Test(arguments: ["it's \"quoted\" $(rm).txt", "नमस्ते 🎉.txt", "two\nlines.txt", "-rf", " space "]) func strangeNames(name: String) async throws {
        let box = try Sandbox(); let f = box.file(name, locked: true)
        let d = await FileInspector().inspect(f)
        #expect(say(d) == ["This file is locked."]); #expect(d.completeness == .complete)
        guard case .unlock(let items) = d.findings[0].remedy else { return }
        #expect(try await FileActions().unlock(items, userConfirmed: false).unlocked == 1); #expect(flags(f) == 0)
    }
    @Test func aTerminalWritingToAFileGetsFittingAdvice() {
        func shell(_ e: Evidence) -> Finding { Finding(reason: .heldBy(Blocker(id: UUID(), displayName: "zsh", kind: .shell, processes: [], evidence: [e], quitTarget: nil, host: HostApp(name: "Terminal", identity: identity("/t")), bundlePath: nil)), remedy: .explainOnly) }
        #expect(Labels.explain(shell(.workingFolder("/a/b"))).contains("cd ~"))
        #expect(Labels.explain(shell(.openFile("/a/b.log"))) == "Something in a Terminal window has `b.log` open. Wait until it's done, or close that window.")
    }

    @Test func aRunningAppIsFoundByItsBundle() async throws {
        let box = try Sandbox(); let app = try box.folder("Demo.app")
        // Like Chrome, which runs from a copy of itself in a hidden folder.
        let apps = FakeApps([70: AppInfo(name: "Demo", bundlePath: app.path, isRegular: true)])
        let resolver = ProcessResolver(processes: FakeProcesses([snap("/private/var/folders/x/clone/Demo.app.bundle/Contents/MacOS/Demo", pid: 70), snap("\(app.path)/Contents/Helper", pid: 71, parent: 70), snap("/System/Library/CoreServices/NotificationCenter.app/Contents/MacOS/NotificationCenter", pid: 72)]),
                                       apps: apps, guard: ProcessGuard(userID: 501, ownPID: 999))
        let texts = OpenFileProcess(pid: 72, command: "NC", user: "user", files: [OpenFile(descriptor: .open("4"), access: "r", name: "\(app.path)/Contents/InfoPlist.strings")])
        let rows = [texts, OpenFileProcess(pid: 71, command: "Helper", user: "user", files: [OpenFile(descriptor: .mapped, access: nil, name: "\(app.path)/Contents/Helper")])]
        let d = await FileInspector(scanner: FakeScanner(result: ScanResult(processes: rows, status: .finished)), resolver: resolver, apps: apps).inspect(app)
        #expect(say(d) == ["Demo is running."]); #expect(d.findings.first?.blocker?.quitTarget?.pid == 70)
        #expect(Labels.headline(FileProblem(url: app, findings: d.findings, completeness: .complete)) == "Demo is running")
    }

    // MARK: Folders

    @Test func locksInsideAreCountedAndLinksAreNotFollowed() async throws {
        let box = try Sandbox(), outside = try Sandbox(); let dir = try box.folder("node_modules/deep/er")
        let root = box.url.appendingPathComponent("node_modules"), secret = outside.file("secret", locked: true)
        for n in ["a", "b"] { let f = dir.appendingPathComponent(n); FileManager.default.createFile(atPath: f.path, contents: nil); box.lock(f) }
        symlink(outside.url.path, root.appendingPathComponent("link").path)
        #expect(say(await inspector().inspect(root)) == ["2 things inside are locked."])
        box.lock(root); let d = await inspector().inspect(root)
        #expect(say(d) == ["This folder and 2 things inside it are locked."])
        guard case .unlock(let items) = d.findings[0].remedy else { Issue.record("\(d)"); return }
        #expect(!items.contains { $0.path.contains("secret") })
        await #expect(throws: UnlockError.notConfirmed) { try await FileActions().unlock(items, userConfirmed: false) }
        #expect(flags(root) == UInt32(UF_IMMUTABLE))
        #expect(try await FileActions().unlock(items, userConfirmed: true) == UnlockResult(unlocked: 3))
        #expect(await inspector().inspect(root).findings.isEmpty); #expect(flags(secret) == UInt32(UF_IMMUTABLE))
    }
    @Test func aLockedFolderInsideIsOneProblemNotMany() async throws {
        let box = try Sandbox(); let inner = try box.folder("top/inner")
        for n in 0..<5 { FileManager.default.createFile(atPath: inner.appendingPathComponent("\(n)").path, contents: nil) }
        box.lock(inner)
        #expect(say(await inspector().inspect(box.url.appendingPathComponent("top"))) == ["1 thing inside is locked."])
    }
    @Test func thingsWithoutPermissionInsideAreCounted() async throws {
        let box = try Sandbox(); let inner = try box.folder("top/inner")
        FileManager.default.createFile(atPath: inner.appendingPathComponent("x").path, contents: nil); chmod(inner.path, 0o500)
        #expect(say(await inspector().inspect(box.url.appendingPathComponent("top"))) == ["You don't have permission to delete 1 thing inside."])
    }
    @Test func whatCouldntBeCheckedIsSaid() async throws {
        let box = try Sandbox(); let inner = try box.folder("top/inner"), top = box.url.appendingPathComponent("top")
        #expect(await inspector(tree: TreeWalk(timeout: .zero)).inspect(top).completeness == .partial("it took too long"))
        #expect(await inspector(status: .timedOut).inspect(top).completeness == .partial("it took too long"))
        #expect(await inspector(status: .failed("raw tool text")).inspect(top).completeness == .partial("macOS didn't let me see everything"))
        chmod(inner.path, 0)
        #expect(await inspector().inspect(top).completeness == .partial("some folders inside can't be opened"))
    }
    @Test func cancellingStopsTheWalk() async throws {
        let box = try Sandbox(); for n in 0..<600 { _ = box.file("\(n)") }
        let task = Task { while !Task.isCancelled { await Task.yield() }; return await TreeWalk().walk(box.url) { _ in } }
        task.cancel()
        #expect(await task.value.status == .cancelled)
    }

    // MARK: Unlocking

    @Test func unlockingALinkNeverChangesItsTarget() async throws {
        let box = try Sandbox(); let f = box.file("a.txt", locked: true), link = box.url.appendingPathComponent("link")
        symlink(f.path, link.path)
        _ = try await FileActions().unlock([#require(FileID(path: link.path))], userConfirmed: true)
        #expect(flags(f) == UInt32(UF_IMMUTABLE))
        box.lock(link); _ = try await FileActions().unlock([#require(FileID(path: link.path))], userConfirmed: true)
        #expect(flags(link) == 0); #expect(flags(f) == UInt32(UF_IMMUTABLE))
    }
    @Test func somethingElseAtThatPathIsLeftAlone() async throws {
        let box = try Sandbox(); let f = box.file("a.txt", locked: true); let id = try #require(FileID(path: f.path))
        lchflags(f.path, 0); try FileManager.default.moveItem(at: f, to: box.url.appendingPathComponent("old"))
        let new = box.file("a.txt", locked: true)
        #expect(try await FileActions().unlock([id], userConfirmed: true) == UnlockResult(changed: 1)); #expect(flags(new) == UInt32(UF_IMMUTABLE))
    }
    @Test func otherFlagsAndPermissionsStay() async throws {
        let box = try Sandbox(); let f = box.file("a.txt"); chmod(f.path, 0o640); box.lock(f, UF_IMMUTABLE | UF_HIDDEN)
        #expect(try await FileActions().unlock([#require(FileID(path: f.path))], userConfirmed: false) == UnlockResult(unlocked: 1))
        var s = stat(); lstat(f.path, &s); #expect(s.st_flags == UInt32(UF_HIDDEN)); #expect(s.st_mode & 0o777 == 0o640)
    }
}

@Suite(.timeLimit(.minutes(1))) @MainActor struct FileModelTests {
    func model(_ scans: [ScanResult] = [ScanResult(processes: [], status: .finished)], quitter: FakeQuitter = FakeQuitter()) -> FileModel {
        let apps = FakeApps([50: AppInfo(name: "VLC", bundlePath: "/Applications/VLC.app", isRegular: true)])
        let resolver = ProcessResolver(processes: FakeProcesses([snap("/Applications/VLC.app/Contents/MacOS/VLC", pid: 50)]), apps: apps, guard: ProcessGuard(userID: 501, ownPID: 999))
        return FileModel(inspector: FileInspector(scanner: StepScanner(scans), resolver: resolver, apps: apps), quitter: quitter, unlocker: FileActions())
    }
    func settle(_ m: FileModel, until done: (FileState) -> Bool = { !$0.isBusy }) async throws {
        for _ in 0..<800 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(5)) }
        Issue.record("stuck in \(m.state)")
    }
    let none = ScanResult(processes: [], status: .finished)
    let vlc = ScanResult(processes: [OpenFileProcess(pid: 50, command: "VLC", user: "user", files: [OpenFile(descriptor: .open("3"), access: "r", name: "/x/a.txt")])], status: .finished)

    @Test func nothingFoundIsNotCalledFixed() async throws {
        let box = try Sandbox(); let m = model(); m.check([box.file("a.txt")]); try await settle(m)
        guard case .clear = m.state else { Issue.record("\(m.state)"); return }
    }
    @Test func unlockThenQuitThenFree() async throws {
        let box = try Sandbox(); let f = box.file("a.txt", locked: true); let m = model([vlc, vlc, none])
        m.check([f]); try await settle(m)
        guard case .unlock(let items)? = m.state.problem?.findings.first?.remedy else { Issue.record("\(m.state)"); return }
        m.unlock(items); try await settle(m); #expect(flags(f) == 0)
        guard case .quit(let b)? = m.state.problem?.findings.first?.remedy else { Issue.record("\(m.state)"); return }
        m.quit(b); try await settle(m) { if case .free = $0 { true } else { false } }
    }
    @Test func severalUnlocksAskFirst() async throws {
        let box = try Sandbox(); let a = box.file("a", locked: true), b = box.file("b", locked: true); let m = model()
        m.check([box.url]); try await settle(m)
        guard case .unlock(let items)? = m.state.problem?.findings.first?.remedy else { Issue.record("\(m.state)"); return }
        m.unlock(items)
        guard case .confirmingUnlock = m.state else { Issue.record("\(m.state)"); return }
        #expect(flags(a) != 0); m.cancelUnlock(); #expect(flags(b) != 0)
        m.unlock(items); m.confirmUnlock(); try await settle(m); #expect(flags(a) == 0 && flags(b) == 0)
        guard case .free = m.state else { Issue.record("\(m.state)"); return }
    }
    @Test func forceComesOnlyAfterWaiting() async throws {
        let box = try Sandbox(); let f = box.file("a.txt"); let q = FakeQuitter(exitsAfterWaits: 100); let m = model([vlc, none], quitter: q)
        m.check([f]); try await settle(m)
        guard case .quit(let b)? = m.state.problem?.findings.first?.remedy else { Issue.record("\(m.state)"); return }
        m.forceQuit(b, userConfirmed: true); #expect(q.log.isEmpty)
        m.quit(b); try await settle(m) { $0.waitStage == .canForce }
        m.forceQuit(b, userConfirmed: false); #expect(q.log == ["ask 50"])
        m.forceQuit(b, userConfirmed: true); try await settle(m) { if case .free = $0 { true } else { false } }
        #expect(q.log == ["ask 50", "force 50 true"])
    }
    @Test func quittingIsNotTheMainFixWhenItCantHelp() async throws {
        let box = try Sandbox(); let dir = try box.folder("shared"); let f = dir.appendingPathComponent("a.txt")
        FileManager.default.createFile(atPath: f.path, contents: nil); chmod(dir.path, 0o500); let m = model([vlc])
        m.check([f]); try await settle(m)
        #expect(m.state.problem?.findings.count == 2); #expect(m.state.problem?.mainFix == nil)
    }
    @Test func somethingBusyDoesntHideAFixThatHelps() {
        let app = Blocker(id: UUID(), displayName: "A", kind: .app, processes: [], evidence: [], quitTarget: identity("/a"), host: nil, bundlePath: nil)
        let busy = Blocker(id: UUID(), displayName: "Spotlight", kind: .system, processes: [], evidence: [], quitTarget: nil, host: nil, bundlePath: nil)
        func main(_ f: [Finding]) -> Int? { FileProblem(url: URL(fileURLWithPath: "/a"), findings: f, completeness: .complete).mainFix }
        let wait = Finding(reason: .heldBy(busy), remedy: .explainOnly), quit = Finding(reason: .heldBy(app), remedy: .quit(app))
        #expect(main([wait, quit]) == 1); #expect(main([wait]) == nil); #expect(main([]) == nil)
        #expect(main([Finding(reason: .protectedBySystem, remedy: .explainOnly), quit]) == nil)
    }
    @Test func aPartialCheckIsNeverCalledFree() async throws {
        let box = try Sandbox(); let m = model([ScanResult(processes: [], status: .timedOut)]); m.check([box.file("a.txt")]); try await settle(m)
        #expect(try Sentences.completeness(#require(m.state.problem)) == "I didn't find a reason, but I only checked part of it: it took too long.")
    }
    @Test func cancelDropsTheResult() async throws {
        let box = try Sandbox(); let m = model([vlc]); m.check([box.file("a.txt")]); m.reset()
        try await Task.sleep(for: .milliseconds(100)); #expect(m.state.isIdle)
    }
    @Test func severalFilesAreTakenOneAtATime() async throws {
        let box = try Sandbox(); let m = model(); m.check([box.file("a"), box.file("b")]); try await settle(m)
        #expect(m.state.problem?.note == Sentences.oneAtATime); #expect(m.state.problem?.url.lastPathComponent == "a")
        #expect(try Labels.headline(#require(m.state.problem)) == Labels.nothingFound)
    }

    /// The real tools, and a program that the test starts itself.
    @Test func aRealOpenFileIsNamedQuitAndFree() async throws {
        let box = try Sandbox(); let f = box.file("नोट्स.txt"); let child = Process()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/tail"); child.arguments = ["-f", f.path]; child.standardOutput = FileHandle.nullDevice
        try child.run(); defer { child.terminate() }
        try await Task.sleep(for: .milliseconds(200))
        let m = FileModel(); m.check([f]); try await settle(m)
        guard case .quit(let b)? = m.state.problem?.findings.first?.remedy else { Issue.record("\(m.state)"); return }
        #expect(b.processes.map(\.pid) == [child.processIdentifier]); #expect(Sentences.held(b) == "tail has `नोट्स.txt` open.")
        m.quit(b); try await settle(m) { if case .free = $0 { true } else { false } }
        #expect(FileManager.default.fileExists(atPath: f.path)) // Wholdit never deletes
    }
}
