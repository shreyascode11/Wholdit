import Darwin
import Foundation
import Testing
@testable import WholditKit

/// Every test works in folders of its own in the temporary folder, which stand in for drives.
private final class Box {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("wholdit-format-\(UUID().uuidString)", isDirectory: true)
    init() throws { for d in [drive, mac] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) } }
    deinit { try? FileManager.default.removeItem(at: root) }
    var drive: URL { root.appendingPathComponent("drive", isDirectory: true) }
    var mac: URL { root.appendingPathComponent("mac", isDirectory: true) }
    @discardableResult func put(_ path: String, _ data: Data = Data("hello".utf8), in base: URL? = nil) throws -> URL {
        let url = (base ?? drive).appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        return url
    }
    func names(_ url: URL) -> [String] { ((try? FileManager.default.subpathsOfDirectory(atPath: url.path)) ?? []).sorted() }
}
private func random(_ n: Int) -> Data { Data((0..<n).map { _ in UInt8.random(in: 0...255) }) }

@Suite struct DriveFormatTests {
    // What statfs said about four small disk images and the startup disk on macOS 27.2.1.
    @Test(arguments: [("exfat", 0, "exFAT"), ("msdos", 2, "FAT32"), ("hfs", 0, "Mac OS Extended"), ("apfs", 1, "APFS"), ("ntfs", 0, "NTFS")]) func names(_ type: String, _ sub: Int, _ name: String) {
        #expect(DriveFormat(type: type, subtype: UInt32(sub))?.name == name)
    }
    @Test func neverGuesses() {
        #expect(DriveFormat(type: "something", subtype: 0) == nil); #expect(DriveFormat(type: "smbfs", subtype: 0) == nil)
        #expect(DriveFormat(type: "msdos", subtype: 1)?.name == "FAT")
    }
    @Test func whereItWorks() {
        let fit = { (f: DriveFormat, ro: Bool) in DriveFit(f, isReadOnly: ro) }
        #expect(fit(.exFAT, false).worksOnBoth); #expect(fit(.exFAT, false).biggestFile == nil)
        #expect(fit(.fat32, false).worksOnBoth); #expect(fit(.fat32, false).biggestFile == 4_294_967_295)
        #expect(!fit(.apfs, false).windowsCanUse); #expect(!fit(.macExtended, false).windowsCanUse)
        #expect(fit(.ntfs, true).windowsCanUse); #expect(!fit(.ntfs, true).macCanWrite)
        #expect(fit(.ntfs, false).worksOnBoth, "with an extra driver, a Mac can write to NTFS")
        #expect(!fit(.exFAT, true).worksOnBoth, "a drive with its switch on lock")
    }
}

@Suite struct DriveCopierTests {
    let copier = DriveCopier()
    private func copy(_ box: Box, limit: Int64? = nil) throws -> (folder: URL, report: CopyReport) {
        let tally = try copier.measure(box.drive), folder = try copier.newFolder(named: "USB", in: box.mac)
        return (folder, try copier.copy(from: box.drive, to: folder, expecting: tally) { _ in })
    }

    @Test func copiesEverythingAndChecksIt() throws {
        let box = try Box(), big = random(9_000_000)
        try box.put("lecture.mp4", big); try box.put("नोट्स/a b/☕️ \"x\"\nnewline.txt"); try box.put(".hidden"); try box.put("empty", Data())
        try FileManager.default.createDirectory(at: box.drive.appendingPathComponent("an empty folder"), withIntermediateDirectories: true)
        let old = Date(timeIntervalSince1970: 1_000_000_000)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: box.drive.appendingPathComponent(".hidden").path)
        let (folder, report) = try copy(box)
        #expect(report.problems.isEmpty); #expect(report.files == 4); #expect(report.bytes == 9_000_010)
        #expect(box.names(folder) == box.names(box.drive))
        #expect(try Data(contentsOf: folder.appendingPathComponent("lecture.mp4")) == big)
        #expect(try FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(".hidden").path)[.modificationDate] as? Date == old)
    }

    @Test func leavesTheOriginalAlone() throws {
        let box = try Box(); try box.put("a/b.txt")
        let before = try copier.measure(box.drive).stamp
        _ = try copy(box)
        #expect(try copier.measure(box.drive).stamp == before); #expect(box.names(box.drive) == ["a", "a/b.txt"])
    }

    @Test func leavesOutWhatMacOSAndWindowsKeepForThemselves() throws {
        let box = try Box()
        for junk in [".Spotlight-V100/x", ".fseventsd/x", ".Trashes/501/deleted.txt", "System Volume Information/x", "$RECYCLE.BIN/x"] { try box.put(junk) }
        try box.put("photos/.Trashes/kept.txt"); try box.put("a.txt")
        let (folder, report) = try copy(box)
        #expect(box.names(folder) == ["a.txt", "photos", "photos/.Trashes", "photos/.Trashes/kept.txt"], "only at the top of the drive"); #expect(report.files == 2)
    }

    @Test func neverWritesOverSomething() throws {
        let box = try Box(); try box.put("USB copy/mine.txt", Data("mine".utf8), in: box.mac); try box.put("a.txt")
        let first = try copy(box).folder, second = try copy(box).folder
        #expect(first.lastPathComponent == "USB copy 2"); #expect(second.lastPathComponent == "USB copy 3")
        #expect(try String(contentsOf: box.mac.appendingPathComponent("USB copy/mine.txt"), encoding: .utf8) == "mine")
        // The same name in a folder that already has it is a problem, not a replacement.
        let target = box.root.appendingPathComponent("target"); try box.put("target/a.txt", Data("other".utf8), in: box.root)
        let report = try copier.copy(from: box.drive, to: target, expecting: try copier.measure(box.drive)) { _ in }
        #expect(report.problems.map(\.path) == ["a.txt"]); #expect(try String(contentsOf: target.appendingPathComponent("a.txt"), encoding: .utf8) == "other")
    }

    @Test func saysWhatItCouldNotRead() throws {
        let box = try Box(); try box.put("ok.txt"); let secret = try box.put("dir/secret.txt"), folder = box.drive.appendingPathComponent("closed")
        try box.put("closed/inside.txt")
        chmod(secret.path, 0); chmod(folder.path, 0); defer { chmod(folder.path, 0o755) }
        let report = try copy(box).report
        #expect(report.problems.map(\.path).sorted() == ["closed", "dir/secret.txt"]); #expect(report.files == 1)
    }

    @Test func noticesACopyThatIsDifferent() throws {
        let box = try Box(), a = random(5_000_000); var b = a; b[4_900_000] ^= 1
        let x = try box.put("x", a), y = try box.put("y", b), z = try box.put("z", a), short = try box.put("s", a.dropLast())
        #expect(DriveCopier.isSame(x, z)); #expect(!DriveCopier.isSame(x, y)); #expect(!DriveCopier.isSame(x, short)); #expect(!DriveCopier.isSame(x, box.drive.appendingPathComponent("no")))
    }

    @Test func noticesThatTheDriveChanged() throws {
        let box = try Box(); try box.put("a.txt")
        let tally = try copier.measure(box.drive); try box.put("late.txt")
        let report = try copier.copy(from: box.drive, to: try copier.newFolder(named: "USB", in: box.mac), expecting: tally) { _ in }
        #expect(report.hasChanged)
    }

    @Test func copiesLinksAsLinks() throws {
        let box = try Box(); try box.put("real.txt")
        try FileManager.default.createSymbolicLink(atPath: box.drive.appendingPathComponent("link").path, withDestinationPath: "/etc")
        let (folder, report) = try copy(box)
        #expect(report.problems.isEmpty); #expect(try FileManager.default.destinationOfSymbolicLink(atPath: folder.appendingPathComponent("link").path) == "/etc")
    }

    @Test func findsNamesThatWindowsRefuses() throws {
        let box = try Box(); for n in ["ok.txt", "what?.txt", "a:b", "ends with dot.", "CON", "con.txt", "context.txt"] { try box.put(n) }
        #expect(try copier.measure(box.drive).oddNames.sorted() == ["CON", "a:b", "con.txt", "ends with dot.", "what?.txt"])
    }

    @Test func canBeStopped() async throws {
        let box = try Box(); for i in 0..<20 { try box.put("\(i)", random(200_000)) }
        let copier = copier, drive = box.drive, folder = try copier.newFolder(named: "USB", in: box.mac), tally = try copier.measure(drive)
        let task = Task.detached { try copier.copy(from: drive, to: folder, expecting: tally) { p in if p.done > 500_000 { withUnsafeCurrentTask { $0?.cancel() } } } }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(box.names(folder).count < 20)
    }

    @Test func countsUpToTheTotal() throws {
        let box = try Box(); try box.put("a", random(3_000_000)); try box.put("b", random(100))
        nonisolated(unsafe) var seen: [CopyProgress] = []
        _ = try copier.copy(from: box.drive, to: try copier.newFolder(named: "USB", in: box.mac), expecting: try copier.measure(box.drive)) { seen.append($0) }
        #expect(seen.last?.isChecking == true); #expect(seen.last?.fraction == 1); #expect(zip(seen, seen.dropFirst()).allSatisfy { $0.fraction <= $1.fraction })
    }
}
