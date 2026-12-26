import Foundation
import Testing
@testable import WholditKit

/// The whole way on a real disk image that the test makes, erases and removes itself. Needs about 20 seconds, and alone, because other tests measure time:
/// `WHOLDIT_DISK_TESTS=1 scripts/test.sh --filter FormatDiskTests`
@Suite(.enabled(if: ProcessInfo.processInfo.environment["WHOLDIT_DISK_TESTS"] == "1"), .serialized, .timeLimit(.minutes(2))) struct FormatDiskTests {
    @discardableResult private func run(_ tool: String, _ arguments: [String]) throws -> (status: Int32, output: String) {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: tool); p.arguments = arguments; p.standardOutput = pipe; p.standardError = pipe
        try p.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }
    /// `disk7` for an image that was just attached: the only whole disk with the size that this test chose.
    private func attach(_ image: URL) throws -> String {
        let out = try run("/usr/bin/hdiutil", ["attach", image.path]).output
        let disks = out.split(separator: "\n").filter { $0.hasPrefix("/dev/disk") && $0.contains("partition_scheme") }.compactMap { $0.split(separator: " ").first.map { String($0.dropFirst(5)).trimmingCharacters(in: .whitespaces) } }
        return try #require(disks.first)
    }

    @MainActor private func wholeWay(from fs: String, size: String, expecting format: DriveFormat) async throws {
        let box = FileManager.default.temporaryDirectory.appendingPathComponent("wholdit-disk-\(UUID().uuidString)", isDirectory: true), mac = box.appendingPathComponent("mac", isDirectory: true)
        try FileManager.default.createDirectory(at: mac, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: box) }
        let image = box.appendingPathComponent("stick.dmg"), name = "WT\(Int.random(in: 1000...9999))"
        try #require(run("/usr/bin/hdiutil", ["create", "-size", size, "-fs", fs, "-volname", name, image.path]).status == 0)
        let disk = try attach(image)
        defer { _ = try? run("/usr/bin/hdiutil", ["detach", "/dev/\(disk)"]) }

        let disks = VolumeActions(), facts = RealDiskFacts()
        let old = try #require(disks.mounted().first { $0.name == name })
        #expect(old.disk == disk); #expect(old.format == format); #expect(!facts.hasOtherParts(old)); #expect(!facts.isTimeMachine(old))
        #expect(facts.place(old.url)?.disk == disk); #expect(facts.place(mac)?.disk != disk)

        let big = Data((0..<6_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31 >> 3) }), note = Data("a tag".utf8)
        try FileManager.default.createDirectory(at: old.url.appendingPathComponent("Fotos/नोट्स"), withIntermediateDirectories: true)
        try big.write(to: old.url.appendingPathComponent("Fotos/big.bin")); try note.write(to: old.url.appendingPathComponent("Fotos/नोट्स/é.txt"))
        _ = note.withUnsafeBytes { setxattr(old.url.appendingPathComponent("Fotos/big.bin").path, "user.wholdit", $0.baseAddress, note.count, 0, 0) }

        let model = FormatModel(disks: disks, facts: facts)
        func settle(_ step: String, _ done: (FormatState) -> Bool) async throws {
            for _ in 0..<1500 { if done(model.state) { return }; model.disksChanged(); try await Task.sleep(for: .milliseconds(20)) }
            Issue.record("\(step): \(model.state)")
        }
        model.open(old); model.save(in: mac)
        try await settle("copy") { !$0.isBusy }
        guard case .saved(let saved, _) = model.state else { Issue.record("\(model.state)"); return }
        #expect(try Data(contentsOf: saved.folder.appendingPathComponent("Fotos/big.bin")) == big)
        #expect(getxattr(saved.folder.appendingPathComponent("Fotos/big.bin").path, "user.wholdit", nil, 0, 0, 0) == note.count)
        let names = try FileManager.default.subpathsOfDirectory(atPath: saved.folder.path)
        #expect(!names.contains { AppPath.baseName($0).hasPrefix("._") }, "the second files of exFAT came along inside the first ones")
        var ready = false
        model.prepareToErase { ready = true }; try await settle("check") { _ in ready }

        // What the user does in Disk Utility, on the image that this test made.
        let erase = try run("/usr/sbin/diskutil", ["eraseDisk", "ExFAT", "WTNEW", "MBR", disk])
        #expect(erase.status == 0, "\(erase.output)")
        try await settle("erase") { if case .erased = $0 { true } else { false } }
        guard case .erased(_, let new) = model.state else { return }
        #expect(new.name == "WTNEW"); #expect(new.format == .exFAT)
        model.copyBack(); try await settle("copy back") { !$0.isBusy }
        guard case .finished(let end, _) = model.state else { Issue.record("\(model.state)"); return }
        #expect(try Data(contentsOf: end.url.appendingPathComponent("Fotos/big.bin")) == big); #expect(try Data(contentsOf: end.url.appendingPathComponent("Fotos/नोट्स/é.txt")) == note)
        #expect(getxattr(end.url.appendingPathComponent("Fotos/big.bin").path, "user.wholdit", nil, 0, 0, 0) == note.count)
        #expect(FileManager.default.fileExists(atPath: saved.folder.appendingPathComponent("Fotos/big.bin").path))
    }

    @Test func fromAPFS() async throws { try await wholeWay(from: "APFS", size: "81m", expecting: .apfs) }
    @Test func fromMacExtended() async throws { try await wholeWay(from: "HFS+", size: "83m", expecting: .macExtended) }
    @Test func fromExFAT() async throws { try await wholeWay(from: "ExFAT", size: "87m", expecting: .exFAT) }

    @Test func seesASecondPart() throws {
        let box = FileManager.default.temporaryDirectory.appendingPathComponent("wholdit-disk-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: box, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: box) }
        let image = box.appendingPathComponent("two.dmg"), name = "WT\(Int.random(in: 1000...9999))"
        try #require(run("/usr/bin/hdiutil", ["create", "-size", "91m", "-fs", "HFS+", "-volname", name, image.path]).status == 0)
        let disk = try attach(image)
        defer { _ = try? run("/usr/bin/hdiutil", ["detach", "/dev/\(disk)"]) }
        let split = try run("/usr/sbin/diskutil", ["partitionDisk", disk, "2", "GPT", "ExFAT", "WTONE", "45m", "ExFAT", "WTTWO", "0"])
        #expect(split.status == 0, "\(split.output)")
        _ = try run("/usr/sbin/diskutil", ["unmount", "/Volumes/WTTWO"])
        let one = try #require(VolumeActions().mounted().first { $0.disk == disk })
        #expect(RealDiskFacts().hasOtherParts(one), "the second one isn't mounted, and would be erased too")
    }
}
