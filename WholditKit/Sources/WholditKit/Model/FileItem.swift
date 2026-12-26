import Darwin
import Foundation

/// One item on disk, as it was when it was looked at. The path alone could point at something else later.
public struct FileID: Sendable, Hashable {
    public let path: String
    let device: dev_t
    let inode: ino_t

    init(path: String, _ info: stat) { self.path = path; device = info.st_dev; inode = info.st_ino }
    /// Never follows a symlink. `nil` when nothing is there.
    init?(path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        self.init(path: path, info)
    }
}

public enum ItemKind: Sendable, Hashable { case file, folder, app, shortcut }
