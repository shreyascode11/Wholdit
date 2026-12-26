import Darwin

public enum UnlockError: Error, Sendable, Hashable { case notConfirmed }

public struct UnlockResult: Sendable, Hashable {
    public var unlocked = 0
    public var refused = 0
    /// Something else is at that path now, so it was left alone.
    public var changed = 0
}

protocol FileUnlocking: Sendable {
    func unlock(_ items: [FileID], userConfirmed: Bool) async throws -> UnlockResult
}

/// The only thing Wholdit ever changes about a file: the user's own lock. It never deletes, moves or renames.
public struct FileActions: FileUnlocking {
    public init() {}

    public func unlock(_ items: [FileID], userConfirmed: Bool) async throws -> UnlockResult {
        guard items.count <= 1 || userConfirmed else { throw UnlockError.notConfirmed }
        var result = UnlockResult()
        for item in items {
            var info = stat()
            guard lstat(item.path, &info) == 0, FileID(path: item.path, info) == item else { result.changed += 1; continue }
            // `lchflags` changes a symlink itself, never what it points to. All other flags stay as they are.
            if ItemFacts.isLocked(info.st_flags) { _ = lchflags(item.path, info.st_flags & ~UInt32(UF_IMMUTABLE)) }
            if lstat(item.path, &info) == 0, !ItemFacts.isLocked(info.st_flags) { result.unlocked += 1 } else { result.refused += 1 }
        }
        return result
    }
}
