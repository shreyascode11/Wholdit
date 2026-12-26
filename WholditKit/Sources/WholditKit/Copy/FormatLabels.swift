import Foundation

/// Everything about drives that work on Mac and Windows.
extension Labels {
    public static let openDiskUtility = "Open Disk Utility", showCopy = "Show Copy", copyBack = "Copy Back", stopCopy = "Stop", forgetCopy = "I'm Done with This Copy"
    public static let makeItWork = "Make It Work on Both…", changeToExFAT = "Change to exFAT…", chooseCopyPlace = "Choose where to keep the copy. The drive is only read, and nothing on it changes.", copyHere = "Copy Here"
    public static let formatHint = "Shows where this drive works"
    public static let copyProgress = "Progress"
    public static let dontUnplug = "Don't unplug the drive. You can close this window, the copy goes on."

    // MARK: The row on the start screen

    public static func formatRow(_ v: Volume) -> String? {
        guard let fit = v.fit else { return nil }
        return fit.worksOnBoth ? "Works on Mac and Windows" : fit.windowsCanUse ? "This Mac can only read it" : "Windows can't open it"
    }
    public static func formatJobName(_ s: FormatState) -> String? { name(s).map { "Copy of \($0)" } }
    public static func formatJob(_ s: FormatState) -> String? {
        switch s {
        case .measuring, .rechecking: "Checking the files…"
        case .copying(_, let p, _): "\(p.isChecking ? "Comparing" : "Copying"), \(percent(p))"
        case .saved: "Saved. Next: erase the drive"
        case .erased: "The drive is empty. Next: copy back"
        case .failed: "Needs your attention"
        case .idle, .shown, .finished: nil
        }
    }
    private static func name(_ s: FormatState) -> String? {
        switch s {
        case .idle: nil
        case .shown(let v), .measuring(let v), .copying(let v, _, _), .failed(let v, _, _, _), .finished(let v, _): Sentences.clean(v.name)
        case .saved(let c, _), .rechecking(let c), .erased(let c, _): Sentences.clean(c.volume.name)
        }
    }
    public static func percent(_ p: CopyProgress) -> String { "\(Int(p.fraction * 100))%" }

    // MARK: Cards

    public static func formatHeadline(_ s: FormatState) -> String {
        let drive = name(s) ?? ""
        switch s {
        case .idle: return ""
        case .shown(let v):
            guard let fit = v.fit else { return drive }
            if fit.worksOnBoth { return "\(drive) works on Mac and Windows" }
            return fit.windowsCanUse ? "This Mac can only read \(drive)" : "Windows can't open \(drive)"
        case .measuring: return "Looking at \(drive)…"
        case .copying(_, let p, let isBack): return p.isChecking ? "Comparing every byte…" : isBack ? "Copying back to \(drive)…" : "Copying \(drive)…"
        case .saved(_, let wrong): return wrong == nil ? "Your files are safe on this Mac" : "Erase it once more"
        case .rechecking: return "Making sure nothing changed…"
        case .erased(_, let new): return "\(Sentences.clean(new.name)) is empty and ready"
        case .finished: return "\(drive) works on Mac and Windows"
        case .failed(_, .nothingOnIt, _, _): return "\(drive) is empty"
        case .failed: return couldNot
        }
    }
    public static func formatLine(_ s: FormatState) -> String? {
        switch s {
        case .idle: return nil
        case .shown(let v):
            guard let fit = v.fit else { return nil }
            if fit.worksOnBoth { return "It's formatted as \(fit.format.name)." + (fit.biggestFile.map { " A single file on it can't be bigger than \(($0 + 1).formatted(.byteCount(style: .memory).locale(Locale(identifier: "en_US"))))." } ?? "") }
            if !fit.windowsCanUse { return "It's formatted as \(fit.format.name), which only Macs understand. That can be changed without losing your files:" }
            return fit.format == .ntfs ? "It's formatted as NTFS, which belongs to Windows. That can be changed without losing your files:" : "Some drives have a small switch that locks them. If there isn't one, the drive may be damaged."
        case .measuring: return "Counting the files."
        case .copying(_, let p, _):
            let half = p.total / 2, now = p.isChecking ? p.done - half : p.done
            return "\(size(min(max(0, now), half))) of \(size(half))"
        case .saved(let c, let wrong):
            if let wrong { return "The drive is empty now, but it's formatted as \(wrong.name), so it won't work on both. Your files are safe on this Mac." }
            return "\(count(c.original)), and every byte was compared. They are in “\(Sentences.clean(c.folder.lastPathComponent))”. Now the drive can be erased:"
        case .rechecking: return "Comparing the drive with the copy one last time."
        case .erased(let c, _): return "Shall I put \(count(c.original)) back?"
        case .finished(_, let c):
            let odd = c.original.oddNames, names = odd.isEmpty ? "" : odd.count == 1 ? " Windows may not open “\(Sentences.clean(AppPath.baseName(odd[0])))”, because of its name." : " Windows may not open \(odd.count) of them, because of signs like ? or : in their names."
            return "All your files are back, and every byte was compared.\(names) The copy on this Mac is still there. Delete it yourself when you don't need it any more."
        case .failed(let v, let trouble, let copy, let folder):
            return explain(trouble, v, copy) + (copy == nil ? folder.map { " The unfinished copy is in “\(Sentences.clean($0.lastPathComponent))”. You can delete it." } ?? "" : "")
        }
    }
    public static func formatNote(_ s: FormatState) -> String? {
        if case .saved(let c, nil) = s, c.leavesTrash { "What's in the \(Trash.name) of this drive is not in the copy." } else { nil }
    }
    /// Before anything happens: the whole plan, and who does what.
    public static let formatPlan = ["I copy everything to this Mac and compare every byte.", "You erase the drive in Disk Utility. I show you how.", "I copy everything back."]
    /// The names are the ones that Disk Utility shows.
    public static func eraseSteps(_ v: Volume) -> [String] {
        let bytes = v.diskBytes.map { " It says \(size($0))." } ?? "", isHuge = (v.diskBytes ?? 0) > 2_000_000_000_000
        return ["Click View at the top left, then Show All Devices.", "On the left, click the line above “\(Sentences.clean(v.name))”.\(bytes)",
                "Click Erase. For Format choose ExFAT, and for Scheme \(isHuge ? "GUID Partition Map" : "Master Boot Record").", "Come back here. I'll see it, and copy everything back."]
    }

    static func explain(_ t: FormatTrouble, _ v: Volume, _ copy: SavedCopy?) -> String {
        let drive = Sentences.clean(v.name)
        return switch t {
        case .notErasable: "\(drive) isn't a drive that can be erased."
        case .shares(let names): "\(drive) shares its disk with \(list(names)). Erasing would delete that too, so I leave it alone."
        case .otherParts: "There is another part on this disk that you can't see here. Erasing would delete that too, so I leave it alone."
        case .timeMachine: "This is a Time Machine drive. Time Machine needs the Mac format, so I leave it alone."
        case .nothingOnIt: "There are no files on it. If nothing in its \(Trash.name) matters to you, you can erase it right away:"
        case .unreadable(let paths): "macOS won't let me read \(some(paths)). Without that, the copy wouldn't be complete, so I didn't start."
        case .sameDisk: "That folder is on the drive itself, so it would be erased too. Choose one on your Mac."
        case .folderReadOnly: "I can't write in that folder. Choose another one."
        case .noRoom(let needed, let free): "The copy needs \(size(needed)), and only \(size(free)) are free there."
        case .tooBigForFolder(let format): "One of the files is too big for that place, because it's formatted as \(format.name). Choose another one."
        case .driveGone: copy == nil ? "The drive was disconnected or stopped answering." : "The drive is gone, or it isn't the same any more. Your files are safe on this Mac."
        case .folderGone: "The folder for the copy isn't there any more."
        case .full: "The disk with the copy is full. Nothing on the drive was changed."
        case .incomplete(let paths): copy == nil ? "I couldn't copy \(some(paths)). Don't erase the drive." : "I couldn't copy \(some(paths)) back. Everything is still in the copy on this Mac."
        case .changedMeanwhile: "Something on the drive changed while I was copying. Close what is using it, and start again."
        case .copyChanged: "The copy on this Mac isn't the way I left it. Don't erase the drive before there is a new copy."
        case .driveChanged: "Something on the drive changed after I copied it. Don't erase it. Copy it once more."
        case .notEmpty: "There are files on the drive now. I only copy to an empty one, so that nothing gets mixed up."
        case .noRoomOnDrive: "The drive is too small for the copy now. Everything is still on this Mac."
        case .tooBigForDrive: "One of the files is too big for this format. Erase the drive once more, and choose ExFAT."
        }
    }
    private static func some(_ paths: [String]) -> String {
        let first = paths.prefix(2).map { "`\(Sentences.clean(AppPath.baseName($0)))`" }.joined(separator: ", ")
        return paths.count > 2 ? "\(first) and \(paths.count - 2) more" : first
    }
    private static func count(_ t: DriveTally) -> String { "\(t.files == 1 ? "1 file" : "\(t.files.formatted(.number.locale(Locale(identifier: "en_US")))) files") (\(size(t.bytes)))" }
    static func size(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file, spellsOutZero: false).locale(Locale(identifier: "en_US"))) }

    public static func announcement(_ s: FormatState) -> String? {
        switch s {
        case .idle, .shown, .measuring, .copying, .rechecking: nil
        case .saved, .erased, .finished, .failed: [formatHeadline(s) + ".", formatNote(s), formatLine(s)].compactMap { $0 }.joined(separator: " ").replacingOccurrences(of: "`", with: "")
        }
    }
}
