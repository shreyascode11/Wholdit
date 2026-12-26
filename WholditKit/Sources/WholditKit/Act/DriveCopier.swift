import CryptoKit
import Darwin
import Foundation

/// What is on a drive, or in a folder.
public struct DriveTally: Sendable, Hashable {
    public internal(set) var files = 0
    public internal(set) var bytes: Int64 = 0
    public internal(set) var biggest: Int64 = 0
    /// Changes when a file is added, removed, renamed, resized or saved again.
    public internal(set) var stamp = ""
    /// Names that Windows can't open.
    public internal(set) var oddNames: [String] = []
    /// What macOS won't let us read. Without these, a copy would not be complete.
    public internal(set) var unreadable: [String] = []
}

public struct CopyProgress: Sendable, Hashable {
    /// Every byte counts twice: once when it is copied, and once when it is compared.
    public let done: Int64
    public let total: Int64
    public let isChecking: Bool
    public var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 1 }
}

public struct CopyProblem: Sendable, Hashable {
    /// Inside the drive.
    public let path: String
}
public struct CopyReport: Sendable, Hashable {
    public internal(set) var files = 0
    public internal(set) var bytes: Int64 = 0
    public internal(set) var problems: [CopyProblem] = []
    /// Something was added or saved on the original while it was being copied.
    public internal(set) var hasChanged = false
    public var isComplete: Bool { problems.isEmpty && !hasChanged }
}

public enum CopyError: Error, Sendable, Hashable {
    case sourceGone, targetGone, full
}

/// Copies a whole drive, then compares every byte with the original.
/// It never writes over anything, and removes only its own half-written file.
public struct DriveCopier: Sendable {
    public init() {}

    // MARK: Looking

    public func measure(_ root: URL) throws -> DriveTally {
        var tally = DriveTally(), lines: [String] = []
        try walk(root) { e in
            try Task.checkCancellation()
            if Self.breaksOnWindows(e.name) { tally.oddNames.append(e.path) }
            switch e.kind {
            case .file:
                tally.files += 1; tally.bytes += e.size; tally.biggest = max(tally.biggest, e.size)
                if access(root.path + "/" + e.path, R_OK) != 0 { tally.unreadable.append(e.path) }
            case .link: tally.files += 1
            case .unreadable, .other: tally.unreadable.append(e.path)
            case .folder: break
            }
            // Finder saves how a window looks whenever someone opens it. That isn't a change to the files.
            if e.name != Self.finderNotes { lines.append("\(e.path)\0\(e.kind)\0\(e.kind == .file ? "\(e.size) \(e.modified.tv_sec) \(e.modified.tv_nsec)" : "")") }
        }
        var hash = SHA256()
        for line in lines.sorted() { hash.update(data: Data(line.utf8)); hash.update(data: Data([0xFF])) }
        tally.stamp = hash.finalize().map { String(format: "%02x", $0) }.joined()
        return tally
    }

    /// Nothing that a user put there. A drive that was just erased already has some of macOS's own folders.
    func isEmpty(_ root: URL) -> Bool {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return false }
        return names.allSatisfy { Self.isJunk($0) || $0 == Self.finderNotes || $0.hasPrefix("._") }
    }
    /// Deleted things stay on a drive until its Trash is emptied, and they are not copied.
    func hasTrash(_ root: URL) -> Bool {
        let names = try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(".Trashes/\(getuid())").path)
        return names?.contains { $0 != Self.finderNotes && !$0.hasPrefix("._") } ?? false
    }

    // MARK: Copying

    static let unfinished = " (not finished)"
    /// Always a new folder, so nothing can be written over.
    public func newFolder(named name: String, in parent: URL, unfinished: Bool = false) throws -> URL {
        let mark = unfinished ? Self.unfinished : ""
        for n in 1... {
            let plain = Self.copyName(name, n)
            let url = parent.appendingPathComponent(plain + mark, isDirectory: true)
            if unfinished, Self.exists(parent.appendingPathComponent(plain).path) { continue }
            if mkdir(url.path, 0o755) == 0 { return url }
            if errno != EEXIST { throw errno == ENOSPC ? CopyError.full : .targetGone }
        }
        fatalError("there is always another number")
    }
    /// Takes "(not finished)" off the name. Until then, nobody can mistake half a copy for a whole one.
    func finish(_ folder: URL, named name: String) throws -> URL {
        for n in 1... {
            let url = folder.deletingLastPathComponent().appendingPathComponent(Self.copyName(name, n), isDirectory: true)
            if renamex_np(folder.path, url.path, UInt32(RENAME_EXCL)) == 0 { return url }
            // Some disks can't promise to leave an existing name alone. Then the name simply stays as it is.
            if errno == ENOTSUP || errno == EINVAL { return folder }
            if errno != EEXIST { throw CopyError.targetGone }
        }
        fatalError("there is always another number")
    }
    private static func copyName(_ name: String, _ n: Int) -> String {
        let clean = String(name.map { "/:\0\n".contains($0) ? "-" : $0 }.drop { $0 == "." })
        return (clean.isEmpty ? "Drive" : clean) + " copy" + (n > 1 ? " \(n)" : "")
    }

    /// Blocks until it is done. Stops with `CancellationError` when its task is cancelled.
    public func copy(from source: URL, to target: URL, expecting tally: DriveTally, progress: (CopyProgress) -> Void) throws -> CopyReport {
        var report = CopyReport(), copied: [Entry] = [], folders: [Entry] = [], refused: Set<String> = []
        var done: Int64 = 0
        let total = tally.bytes * 2, from = source.path + "/", to = target.path + "/"
        func tell(_ n: Int64, isChecking: Bool) { done = min(total, done + n); progress(CopyProgress(done: done, total: total, isChecking: isChecking)) }
        func fail(_ e: Entry) throws {
            // A drive that was pulled out would otherwise look like thousands of broken files.
            if !Self.exists(source.path) { throw CopyError.sourceGone }
            if !Self.exists(target.path) { throw CopyError.targetGone }
            if report.problems.last?.path != e.path { report.problems.append(CopyProblem(path: e.path)) }
        }
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 4 << 20, alignment: 16384), second = UnsafeMutableRawBufferPointer.allocate(byteCount: 4 << 20, alignment: 16384)
        defer { buffer.deallocate(); second.deallocate() }
        let keepsMode = !Self.hasTwins(source)

        var entries: [Entry] = []
        try walk(source) { try Task.checkCancellation(); entries.append($0) }
        for e in entries {
            try Task.checkCancellation()
            // Nothing inside a folder that could not be made. The folder itself is in the report.
            if !refused.isEmpty, Self.parents(of: e.path).contains(where: refused.contains) { continue }
            switch e.kind {
            case .folder:
                if mkdir(to + e.path, 0o755) == 0 { folders.append(e) } else { try stopIfFull(); refused.insert(e.path); try fail(e) }
            case .link:
                if let goal = Self.goal(of: from + e.path), symlink(goal, to + e.path) == 0 { copied.append(e) } else { try stopIfFull(); try fail(e) }
            case .file:
                let before = done
                do {
                    try copyFile(from + e.path, to + e.path, mode: keepsMode ? e.mode & 0o777 | 0o600 : 0o644, modified: e.modified, buffer) { tell(Int64($0), isChecking: false) }
                    copied.append(e)
                } catch let trouble as Trouble {
                    if trouble.code == ENOSPC || trouble.code == EDQUOT { throw CopyError.full }
                    if !(trouble.code == EEXIST && e.name == Self.finderNotes) { try fail(e) }
                    // Counts as dealt with, both times.
                    tell(e.size * 2 - (done - before), isChecking: false)
                }
            case .other, .unreadable: try fail(e)
            }
        }
        // Dates last, because every file that is added changes the date of its folder.
        for e in folders.reversed() {
            _ = Self.copyExtras(from + e.path, to + e.path)
            Self.setDate(to + e.path, e.modified)
        }
        // Once for everything. After every file, a slow pendrive with many small files would take forever.
        _ = sync_volume_np(target.path, SYNC_VOLUME_FULLSYNC | SYNC_VOLUME_WAIT)

        for e in copied {
            try Task.checkCancellation()
            let before = done
            let isGood = switch e.kind {
            case .link: Self.goal(of: from + e.path) == Self.goal(of: to + e.path)
            default: try Self.same(from + e.path, to + e.path, buffer, second) { tell(Int64($0), isChecking: true) } && Self.hasSameExtras(from + e.path, to + e.path)
            }
            if isGood { report.files += 1; report.bytes += e.size } else if e.name != Self.finderNotes { try fail(e) }
            if e.kind == .file { tell(max(0, e.size - (done - before)), isChecking: true) }
        }
        for e in folders where !Self.hasSameExtras(from + e.path, to + e.path) { try fail(e) }
        report.hasChanged = try measure(source).stamp != tally.stamp
        done = total
        progress(CopyProgress(done: total, total: total, isChecking: true))
        return report
    }
    private func stopIfFull() throws { if errno == ENOSPC || errno == EDQUOT { throw CopyError.full } }

    private struct Trouble: Error { var code = errno }

    private func copyFile(_ from: String, _ to: String, mode: mode_t, modified: timespec, _ buffer: UnsafeMutableRawBufferPointer, step: (Int) -> Void) throws {
        let input = open(from, O_RDONLY | O_NOFOLLOW)
        guard input >= 0 else { throw Trouble() }
        defer { close(input) }
        let output = open(to, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600) // fails when something is there already
        guard output >= 0 else { throw Trouble() }
        var isWhole = false
        defer { close(output); if !isWhole { unlink(to) } } // our own half-written file
        _ = fcntl(input, F_NOCACHE, 1)
        while true {
            try Task.checkCancellation()
            let n = read(input, buffer.baseAddress, buffer.count)
            if n == 0 { break }
            if n < 0 { if errno == EINTR { continue }; throw Trouble() }
            var written = 0
            while written < n {
                let w = write(output, buffer.baseAddress! + written, n - written)
                if w < 0 { if errno == EINTR { continue }; throw Trouble() }
                written += w
            }
            step(n)
        }
        _ = Self.copyExtras(from, to) // checked later, with everything else
        fchmod(output, mode)
        var times = [modified, modified]
        futimens(output, &times)
        isWhole = true
    }
    private static func setDate(_ path: String, _ date: timespec) { var times = [date, date]; utimensat(AT_FDCWD, path, &times, AT_SYMLINK_NOFOLLOW) }

    // MARK: Comparing

    static func isSame(_ a: URL, _ b: URL) -> Bool {
        let x = UnsafeMutableRawBufferPointer.allocate(byteCount: 1 << 20, alignment: 16384), y = UnsafeMutableRawBufferPointer.allocate(byteCount: 1 << 20, alignment: 16384)
        defer { x.deallocate(); y.deallocate() }
        return (try? same(a.path, b.path, x, y) { _ in }) ?? false
    }
    /// Reads both again from the disks, not from what macOS still remembers of them.
    private static func same(_ a: String, _ b: String, _ x: UnsafeMutableRawBufferPointer, _ y: UnsafeMutableRawBufferPointer, step: (Int) -> Void) throws -> Bool {
        let one = open(a, O_RDONLY | O_NOFOLLOW), two = open(b, O_RDONLY | O_NOFOLLOW)
        defer { if one >= 0 { close(one) }; if two >= 0 { close(two) } }
        var s = stat(), t = stat()
        guard one >= 0, two >= 0, fstat(one, &s) == 0, fstat(two, &t) == 0, s.st_size == t.st_size else { return false }
        for (file, size) in [(one, s.st_size), (two, t.st_size)] {
            _ = fcntl(file, F_NOCACHE, 1)
            if size > 0, let map = mmap(nil, Int(size), PROT_READ, MAP_SHARED, file, 0), map != MAP_FAILED { msync(map, Int(size), MS_INVALIDATE); munmap(map, Int(size)) }
        }
        while true {
            try Task.checkCancellation()
            guard let n = fill(one, x), let m = fill(two, y), n == m else { return false }
            if n == 0 { return true }
            guard memcmp(x.baseAddress!, y.baseAddress!, n) == 0 else { return false }
            step(n)
        }
    }
    /// `nil` when it could not be read. Less than the whole buffer only at the end of the file.
    private static func fill(_ file: Int32, _ buffer: UnsafeMutableRawBufferPointer) -> Int? {
        var n = 0
        while n < buffer.count {
            let r = read(file, buffer.baseAddress! + n, buffer.count - n)
            if r == 0 { break }
            if r < 0 { if errno == EINTR { continue }; return nil }
            n += r
        }
        return n
    }

    // MARK: Tags, colours and other extras that Finder keeps beside a file

    /// macOS writes these itself, and doesn't let an app copy all of them.
    private static let ownExtras: Set<String> = ["com.apple.provenance", "com.apple.quarantine", "com.apple.macl", "com.apple.lastuseddate#PS"]
    private static func extras(_ path: String) -> [String: Data] {
        let size = listxattr(path, nil, 0, XATTR_NOFOLLOW)
        guard size > 0 else { return [:] }
        var names = [CChar](repeating: 0, count: size)
        let got = listxattr(path, &names, size, XATTR_NOFOLLOW)
        guard got > 0 else { return [:] }
        var out: [String: Data] = [:]
        for name in names.prefix(got).split(separator: 0).map({ String(decoding: $0.map(UInt8.init(bitPattern:)), as: UTF8.self) }) where !ownExtras.contains(name) {
            let n = getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW)
            guard n >= 0 else { continue }
            var value = Data(count: n)
            let read = value.withUnsafeMutableBytes { getxattr(path, name, $0.baseAddress, n, 0, XATTR_NOFOLLOW) }
            if read == n { out[name] = value }
        }
        return out
    }
    private static func copyExtras(_ from: String, _ to: String) -> Bool {
        extras(from).allSatisfy { name, value in value.withUnsafeBytes { setxattr(to, name, $0.baseAddress, value.count, 0, XATTR_NOFOLLOW) } == 0 }
    }
    private static func hasSameExtras(_ a: String, _ b: String) -> Bool {
        let copy = extras(b)
        return extras(a).allSatisfy { copy[$0.key] == $0.value }
    }

    // MARK: Walking

    private struct Entry {
        enum Kind { case folder, file, link, other, unreadable }
        let path: String, kind: Kind, size: Int64, modified: timespec, mode: mode_t
        var name: String { AppPath.baseName(path) }
    }
    static let finderNotes = ".DS_Store"
    /// Kept by macOS and Windows for themselves, only at the top of a drive.
    private static let junk: Set<String> = [".spotlight-v100", ".fseventsd", ".trashes", ".temporaryitems", ".documentrevisions-v100", "system volume information", "$recycle.bin"]
    private static func isJunk(_ name: String) -> Bool { junk.contains(name.lowercased()) }

    /// Never leaves the drive, and never follows a link.
    private func walk(_ root: URL, _ visit: (Entry) throws -> Void) throws {
        guard let top = strdup(root.path) else { throw CopyError.sourceGone }
        defer { free(top) }
        var start: [UnsafeMutablePointer<CChar>?] = [top, nil]
        guard let tree = fts_open(&start, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { throw CopyError.sourceGone }
        defer { fts_close(tree) }
        let skip = strlen(top) + 1, twins = Self.hasTwins(root)
        while let item = fts_read(tree) {
            let e = item.pointee
            if e.fts_level == 0 {
                if [FTS_DNR, FTS_ERR, FTS_NS].contains(Int32(e.fts_info)) { throw CopyError.sourceGone }
                continue
            }
            let path = String(cString: e.fts_path + skip), name = AppPath.baseName(path)
            if e.fts_level == 1, Self.isJunk(name) || twins && name.hasPrefix("._") && Self.isJunk(String(name.dropFirst(2))) { fts_set(tree, item, FTS_SKIP); continue }
            let kind: Entry.Kind
            switch Int32(e.fts_info) {
            case FTS_D: kind = .folder
            case FTS_DP: continue
            case FTS_F: kind = .file
            case FTS_SL, FTS_SLNONE: kind = .link
            case FTS_DEFAULT: kind = .other
            default: kind = .unreadable
            }
            if twins, kind == .file, name.hasPrefix("._"), Self.isTwin(root.path + "/" + path) { continue }
            let facts = e.fts_statp?.pointee ?? stat()
            try visit(Entry(path: path, kind: kind, size: kind == .file ? facts.st_size : 0, modified: facts.st_mtimespec, mode: facts.st_mode))
        }
    }

    /// On exFAT and FAT, macOS keeps the extras of `x` in a second file, `._x`. Those come along with `x`.
    private static func hasTwins(_ root: URL) -> Bool {
        var facts = statfs()
        guard statfs(root.path, &facts) == 0 else { return false }
        return ["exfat", "msdos"].contains(withUnsafeBytes(of: &facts.f_fstypename) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) })
    }
    private static func isTwin(_ path: String) -> Bool {
        let folder = (path as NSString).deletingLastPathComponent, owner = folder + "/" + AppPath.baseName(path).dropFirst(2)
        // Without an owner that macOS can read them from, it's copied like any other file.
        guard listxattr(owner, nil, 0, XATTR_NOFOLLOW) > 0 else { return false }
        let file = open(path, O_RDONLY | O_NOFOLLOW)
        guard file >= 0 else { return false }
        defer { close(file) }
        var start = [UInt8](repeating: 0, count: 4)
        return read(file, &start, 4) == 4 && start == [0, 5, 0x16, 7]
    }
    private static func goal(of link: String) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX) + 1)
        let n = readlink(link, &buffer, Int(PATH_MAX))
        return n > 0 ? String(decoding: buffer.prefix(n).map(UInt8.init(bitPattern:)), as: UTF8.self) : nil
    }
    private static func exists(_ path: String) -> Bool { var s = stat(); return lstat(path, &s) == 0 }
    private static func parents(of path: String) -> [String] {
        var out: [String] = [], rest = path
        while let slash = rest.lastIndex(of: "/") { rest = String(rest[..<slash]); out.append(rest) }
        return out
    }

    private static let reserved: Set<String> = Set(["CON", "PRN", "AUX", "NUL"] + (1...9).flatMap { ["COM\($0)", "LPT\($0)"] })
    private static func breaksOnWindows(_ name: String) -> Bool {
        name.hasSuffix(".") || name.hasSuffix(" ") || name.unicodeScalars.contains { "<>:\"\\|?*".unicodeScalars.contains($0) || $0.value < 32 }
            || reserved.contains(name.prefix { $0 != "." }.uppercased())
    }
}
