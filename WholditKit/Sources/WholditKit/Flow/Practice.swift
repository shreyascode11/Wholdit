import Darwin
import Foundation

/// A harmless locked file of our own, so that a new user can try Wholdit when nothing is stuck.
public enum Practice {
    static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Wholdit practice")
    public static let file = folder.appendingPathComponent(Labels.practiceName)

    public static func isPractice(_ url: URL) -> Bool { url.path == file.path }

    /// `nil` when the file couldn't be made. It stays in the temporary folder, which macOS clears by itself.
    public static func make() -> URL? {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // O_EXCL and O_NOFOLLOW: never write into something that is already there.
        let new = open(file.path, O_CREAT | O_EXCL | O_NOFOLLOW | O_WRONLY, 0o600)
        if new >= 0 { close(new) }
        var info = stat()
        guard lstat(file.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, lchflags(file.path, info.st_flags | UInt32(UF_IMMUTABLE)) == 0 else { return nil }
        return file
    }
}
