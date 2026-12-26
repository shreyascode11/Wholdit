import Foundation
import os
import Testing
@testable import WholditKit

private struct FakeFacts: DiskFacts {
    var others = false, timeMachine = false, free: Int64 = 1 << 40, folderDisk = "disk0", fit: DriveFit?, isReadOnly = false
    func hasOtherParts(_ volume: Volume) -> Bool { others }
    func isTimeMachine(_ volume: Volume) -> Bool { timeMachine }
    func place(_ folder: URL) -> Place? { Place(disk: folderDisk, free: free, fit: fit, isReadOnly: isReadOnly) }
}

/// Folders in the temporary folder stand in for the drive before and after the erase.
@Suite(.timeLimit(.minutes(1))) @MainActor final class FormatFlowTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("wholdit-flow-\(UUID().uuidString)", isDirectory: true)
    nonisolated deinit { try? FileManager.default.removeItem(at: root) }
    var mac: URL { root.appendingPathComponent("mac") }

    func usb(_ folder: String = "old", _ format: DriveFormat? = .apfs, device: String = "disk9s1", files: [String: String] = ["a.txt": "one", "b/c.txt": "two"], bytes: Int64 = 64) throws -> Volume {
        let url = root.appendingPathComponent(folder)
        for d in [url, mac] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
        for (path, text) in files {
            let file = url.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: file, atomically: false, encoding: .utf8)
        }
        var v = Volume(url: url, name: "USB", disk: "disk9", isInternal: false, isRoot: false, isVisible: true)
        (v.format, v.device, v.diskBytes) = (format, device, bytes)
        return v
    }
    func settle(_ m: FormatModel, until done: (FormatState) -> Bool) async throws {
        for _ in 0..<800 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(5)) }
        Issue.record("stuck in \(m.state)")
    }
    func isSaved(_ s: FormatState) -> Bool { if case .saved(_, nil) = s { true } else { false } }
    func trouble(_ s: FormatState) -> FormatTrouble? { if case .failed(_, let t, _, _) = s { t } else { nil } }
    func names(_ url: URL) -> [String] { ((try? FileManager.default.subpathsOfDirectory(atPath: url.path)) ?? []).sorted() }

    @Test func theWholeWay() async throws {
        let old = try usb(), disks = FakeDisks([old], [.ejected]), m = FormatModel(disks: disks, facts: FakeFacts())
        m.open(old); #expect(m.state == .shown(old)); #expect(m.isOpen)
        m.save(in: mac); try await settle(m, until: isSaved)
        #expect(names(mac) == ["USB copy", "USB copy/a.txt", "USB copy/b", "USB copy/b/c.txt"]); #expect(names(old.url).count == 3, "the drive is as it was")
        var opened = false
        m.prepareToErase { opened = true }; try await settle(m) { _ in opened }
        m.hide(); #expect(isSaved(m.state), "a copy is never forgotten by looking at something else")

        // The user erases it: the drive goes, and comes back empty with a new name.
        disks.state.withLock { $0.volumes = [] }; m.disksChanged()
        var new = try usb("new", .exFAT, device: "disk9s2", files: [".fseventsd/x": ""]); new = Volume(url: new.url, name: "NEW", disk: "disk12", isInternal: false, isRoot: false, isVisible: true)
        (new.format, new.device, new.diskBytes) = (.exFAT, "disk12s2", 64)
        disks.state.withLock { [new] in $0.volumes = [new] }; m.disksChanged()
        try await settle(m) { if case .erased(_, let v) = $0 { v.name == "NEW" } else { false } }
        #expect(names(new.url) == [".fseventsd", ".fseventsd/x"], "nothing is copied before the user says so")
        m.copyBack(); try await settle(m) { if case .finished = $0 { true } else { false } }
        #expect(names(new.url).filter { !$0.hasPrefix(".fs") } == ["a.txt", "b", "b/c.txt"])
        #expect(names(mac).count == 4, "the copy on the Mac stays")
    }

    @Test func refusesDisksThatHoldMore() throws {
        let v = try usb(), backup = drive("Backup")
        func check(_ all: [Volume], _ facts: FakeFacts = FakeFacts()) -> FormatTrouble? { FormatModel.refusal(v, all, facts) }
        #expect(check([v]) == nil); #expect(check([v, backup]) == .shares(["Backup"])); #expect(check([v], FakeFacts(others: true)) == .otherParts)
        #expect(check([v], FakeFacts(timeMachine: true)) == .timeMachine)
        #expect(check([v, drive("Mac", isRoot: true)]) == .notErasable, "never the startup disk")
        #expect(FormatModel.refusal(drive("NAS", disk: nil), [drive("NAS", disk: nil)], FakeFacts()) == .notErasable)
    }

    @Test func checksTheFolderFirst() async throws {
        let v = try usb(files: ["big": "12345"])
        func result(_ facts: FakeFacts) async throws -> FormatTrouble? {
            let m = FormatModel(disks: FakeDisks([v], [.ejected]), facts: facts)
            m.open(v); m.save(in: mac); try await settle(m) { !$0.isBusy }
            return trouble(m.state)
        }
        #expect(try await result(FakeFacts(folderDisk: "disk9")) == .sameDisk, "a copy on the drive itself would be erased with it")
        #expect(try await result(FakeFacts(isReadOnly: true)) == .folderReadOnly)
        #expect(try await result(FakeFacts(free: 1000)) == .noRoom(needed: 500_004_101, free: 1000))
        #expect(names(mac).isEmpty)
    }

    @Test func anIncompleteCopyNeverLeadsToErasing() async throws {
        let v = try usb(); chmod(v.url.appendingPathComponent("a.txt").path, 0)
        let m = FormatModel(disks: FakeDisks([v], [.ejected]), facts: FakeFacts())
        m.open(v); m.save(in: mac); try await settle(m) { !$0.isBusy }
        #expect(trouble(m.state) == .unreadable(["a.txt"])); #expect(!m.hasJob)
        m.prepareToErase { Issue.record("must not get here") }
    }

    @Test func noticesNewFilesBeforeErasing() async throws {
        let v = try usb(), m = FormatModel(disks: FakeDisks([v], [.ejected]), facts: FakeFacts())
        m.open(v); m.save(in: mac); try await settle(m, until: isSaved)
        try "new".write(to: v.url.appendingPathComponent("late.txt"), atomically: false, encoding: .utf8)
        m.prepareToErase { Issue.record("the drive has a file that isn't in the copy") }
        try await settle(m) { trouble($0) == .driveChanged }
        m.back(); #expect(m.state == .shown(v), "a new copy is needed")
    }

    @Test func noticesThatTheCopyIsGone() async throws {
        let v = try usb(), m = FormatModel(disks: FakeDisks([v], [.ejected]), facts: FakeFacts())
        m.open(v); m.save(in: mac); try await settle(m, until: isSaved)
        try FileManager.default.removeItem(at: mac.appendingPathComponent("USB copy/a.txt"))
        m.prepareToErase { Issue.record("the copy has a hole") }
        try await settle(m) { trouble($0) == .copyChanged }
    }

    @Test func theWrongFormatIsNoted() async throws {
        let v = try usb(), disks = FakeDisks([v], [.ejected]), m = FormatModel(disks: disks, facts: FakeFacts())
        m.open(v); m.save(in: mac); try await settle(m, until: isSaved)
        let again = try usb("again", .macExtended, files: [:]); disks.state.withLock { $0.volumes = [again] }
        m.disksChanged(); try await settle(m) { if case .saved(_, .macExtended) = $0 { true } else { false } }
    }

    @Test func anotherEmptyDriveIsNotIt() async throws {
        let v = try usb(), copier = DriveCopier(), tally = try copier.measure(v.url)
        let saved = SavedCopy(volume: v, folder: mac, original: tally, copy: tally, leavesTrash: false)
        let twin = try usb("twin", .exFAT, device: "disk5s1", files: [:]), other = try usb("other", .exFAT, device: "disk6s1", files: [:], bytes: 128), full = try usb("full", .exFAT, files: ["x": "y"])
        func find(_ all: Volume...) -> Volume? { FormatModel.erased(saved, among: all.enumerated().map { i, v in var w = Volume(url: v.url, name: v.name, disk: "disk\(i + 5)", isInternal: false, isRoot: false, isVisible: true); (w.format, w.device, w.diskBytes) = (v.format, v.device, v.diskBytes); return w }, copier) }
        #expect(find(v, twin) == nil, "the original is still there"); #expect(find(other) == nil); #expect(find(full) == nil); #expect(find(twin)?.url == twin.url)
        #expect(find(twin, try usb("twin2", .exFAT, device: "disk7s1", files: [:])) == nil, "two of them")
    }

    @Test func stoppingLeavesAnUnfinishedFolder() async throws {
        let v = try usb(files: Dictionary(uniqueKeysWithValues: (0..<20).map { ("\($0)", "x") }))
        // The copy waits in the middle of its first file, so the stop always arrives half-way.
        let gate = DispatchSemaphore(value: 0), isStopped = OSAllocatedUnfairLock(initialState: false)
        let m = FormatModel(disks: FakeDisks([v], [.ejected]), facts: FakeFacts()) { if !isStopped.withLock({ $0 }) { _ = gate.wait(timeout: .now() + 20) } }
        m.open(v); m.save(in: mac); try await settle(m) { if case .copying = $0 { true } else { false } }
        m.stop(); #expect(m.state == .shown(v))
        isStopped.withLock { $0 = true }; gate.signal()
        try await Task.sleep(for: .milliseconds(300))
        #expect(m.state == .shown(v)); #expect(names(mac) == ["USB copy (not finished)"], "and no half-written file"); #expect(names(v.url).count == 20)
    }

    @Test func neverCopiesOntoADriveWithFiles() async throws {
        let v = try usb(), disks = FakeDisks([v], [.ejected]), m = FormatModel(disks: disks, facts: FakeFacts())
        m.open(v); m.save(in: mac); try await settle(m, until: isSaved)
        let new = try usb("new", .exFAT, files: [:]); disks.state.withLock { $0.volumes = [new] }
        m.disksChanged(); try await settle(m) { if case .erased = $0 { true } else { false } }
        try "mine".write(to: new.url.appendingPathComponent("a.txt"), atomically: false, encoding: .utf8)
        m.copyBack(); try await settle(m) { trouble($0) == .notEmpty }
        #expect(try String(contentsOf: new.url.appendingPathComponent("a.txt"), encoding: .utf8) == "mine")
        m.back(); #expect(isSaved(m.state), "the copy is still there")
    }
}
