#if DEBUG // the samples aren't in release builds
import Foundation
import Testing
@testable import WholditKit

@Suite @MainActor struct FormatTextTests {
    let all = Dictionary(uniqueKeysWithValues: FormatModel.samples().map { ($0.name, $0.model.state) })
    func text(_ name: String) throws -> String { let s = try #require(all[name]); return [Labels.formatHeadline(s), Labels.formatNote(s), Labels.formatLine(s)].compactMap { $0 }.joined(separator: " ") }

    @Test func saysWhereADriveWorks() throws {
        #expect(try text("format-mac").hasPrefix("Windows can't open SANDISK 64 It's formatted as APFS"))
        #expect(try text("format-fat32") == "SANDISK 64 works on Mac and Windows It's formatted as FAT32. A single file on it can't be bigger than 4 GB.")
        #expect(try text("format-ntfs").hasPrefix("This Mac can only read SANDISK 64"))
    }
    /// Whenever the copy isn't whole, the card must say so, and must not send anyone to erase the drive.
    @Test func warnsBeforeAnythingCanGetLost() throws {
        for name in ["format-incomplete", "format-changed"] { #expect(try text(name).contains("Don't erase"), "\(name)") }
        #expect(try text("format-saved-trash").contains("is not in the copy"))
        for (name, state) in all where name != "format-saved" && !name.hasPrefix("format-saved") { #expect(!(Labels.formatLine(state) ?? "").contains("can be erased"), "\(name)") }
    }
    @Test func stepsNameTheRightDisk() throws {
        guard case .shown(var v) = try #require(all["format-mac"]) else { return }
        #expect(Labels.eraseSteps(v)[1] == "On the left, click the line above “SANDISK 64”. It says 64.02 GB."); #expect(Labels.eraseSteps(v)[2].hasSuffix("Master Boot Record."))
        v.diskBytes = 4_000_000_000_000; #expect(Labels.eraseSteps(v)[2].hasSuffix("GUID Partition Map."), "the other one ends at 2 TB")
    }
    @Test func everyTroubleHasAnExplanation() throws {
        guard case .saved(let copy, _) = try #require(all["format-saved"]) else { return }
        for t in [FormatTrouble.notErasable, .shares(["B"]), .otherParts, .timeMachine, .nothingOnIt, .unreadable(["a"]), .sameDisk, .folderReadOnly, .noRoom(needed: 2, free: 1), .tooBigForFolder(.fat32), .driveGone, .folderGone, .full, .incomplete(["a"]), .changedMeanwhile, .copyChanged, .driveChanged, .notEmpty, .noRoomOnDrive, .tooBigForDrive] {
            for c in [nil, copy] { let s = Labels.explain(t, copy.volume, c); #expect(s.hasSuffix(".") || s.hasSuffix(":")) }
        }
    }
}
#endif
