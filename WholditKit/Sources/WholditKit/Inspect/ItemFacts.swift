import Darwin
import Foundation

/// What macOS says about one item and the folder it is in. Reading them and drawing conclusions are separate, so both can be tested.
struct ItemFacts {
    var item: FileID
    var kind: ItemKind
    var flags: UInt32 = 0
    var owner: uid_t
    var folder: FileID
    var folderFlags: UInt32 = 0
    var folderIsSticky = false
    var folderOwner: uid_t
    var isReadOnlyDrive = false
    /// macOS's own answer to "may I delete this?". It decides; everything else only explains it.
    var mayDelete = true
    var mayRemoveFromFolder = true
    var hasDenyRule = false
    var user: uid_t = geteuid()

    private static let systemFlags = UInt32(SF_IMMUTABLE | SF_APPEND | SF_RESTRICTED | SF_NOUNLINK) | UInt32(UF_DATAVAULT)
    static func isLocked(_ flags: UInt32) -> Bool { flags & UInt32(UF_IMMUTABLE) != 0 }
    static func isProtected(_ flags: UInt32) -> Bool { flags & systemFlags != 0 }

    /// Nothing done to the item can help while one of these is true.
    var finalReason: Reason? {
        if Self.isProtected(flags) { return .protectedBySystem }
        return isReadOnlyDrive ? .readOnlyVolume : nil
    }

    /// Everything except the item's own lock, which is reported together with locks inside it.
    var otherFindings: [Finding] {
        guard !mayDelete else { return [] }
        var out: [Finding] = []
        let name = AppPath.baseName(folder.path)
        if Self.isLocked(folderFlags) {
            out.append(Finding(reason: .folderLocked(name), remedy: folderOwner == user ? .unlock([folder]) : .explainOnly))
        } else if folderFlags & UInt32(SF_IMMUTABLE | SF_APPEND | SF_RESTRICTED) != 0 {
            out.append(Finding(reason: .protectedBySystem, remedy: .explainOnly))
        } else if !mayRemoveFromFolder {
            out.append(Finding(reason: .noPermission(folder: name), remedy: .explainOnly))
        } else if folderIsSticky, owner != user, folderOwner != user {
            out.append(Finding(reason: .ownedByOther(folder: name), remedy: .explainOnly))
        }
        if hasDenyRule { out.append(Finding(reason: .accessRule(kind), remedy: .explainOnly)) }
        // macOS says no, and none of the known reasons fits. Say that instead of guessing.
        if out.isEmpty, !Self.isLocked(flags) { out.append(Finding(reason: .notAllowed, remedy: .explainOnly)) }
        return out
    }
}

extension ItemFacts {
    enum Problem: Error { case missing, notVisible }

    static func read(_ url: URL) throws -> ItemFacts {
        var info = stat(), parent = stat()
        guard lstat(url.path, &info) == 0 else { throw errno == ENOENT || errno == ENOTDIR ? Problem.missing : .notVisible }
        let folder = url.deletingLastPathComponent().path
        guard stat(folder, &parent) == 0 else { throw Problem.notVisible }
        let mode = info.st_mode & S_IFMT
        let kind: ItemKind = mode == S_IFLNK ? .shortcut : mode != S_IFDIR ? .file : url.pathExtension.lowercased() == "app" ? .app : .folder
        // Asked about the folder, because asking about a shortcut would describe the drive it points to.
        var drive = statfs()
        let isReadOnly = statfs(folder, &drive) == 0 && drive.f_flags & UInt32(MNT_RDONLY) != 0
        return ItemFacts(item: FileID(path: url.path, info), kind: kind, flags: info.st_flags, owner: info.st_uid,
                         folder: FileID(path: folder, parent), folderFlags: parent.st_flags, folderIsSticky: parent.st_mode & S_ISVTX != 0, folderOwner: parent.st_uid,
                         isReadOnlyDrive: isReadOnly, mayDelete: mayDelete(url.path), mayRemoveFromFolder: access(folder, Int32(_RMFILE_OK)) == 0,
                         hasDenyRule: AccessRules.denyDelete(url.path))
    }

    static func mayDelete(_ path: UnsafePointer<CChar>) -> Bool { faccessat(AT_FDCWD, path, Int32(_DELETE_OK), AT_SYMLINK_NOFOLLOW) == 0 }
}

enum AccessRules {
    static func denyDelete(_ path: String) -> Bool {
        guard let list = acl_get_link_np(path, ACL_TYPE_EXTENDED) else { return false }
        defer { acl_free(UnsafeMutableRawPointer(list)) }
        guard let text = acl_to_text(list, nil) else { return false }
        defer { acl_free(text) }
        return denyDelete(text: String(cString: text), user: geteuid(), groups: ownGroups())
    }

    static func ownGroups() -> [gid_t] {
        var groups = [gid_t](repeating: 0, count: 64)
        let count = getgroups(Int32(groups.count), &groups)
        return groups.prefix(Int(max(0, count))) + [getegid(), 12] // 12 is "everyone"
    }

    /// Whether the first rule about deleting that applies to this user says no.
    /// A line looks like `group:<UUID>:everyone:12:deny:delete`.
    static func denyDelete(text: String, user: uid_t, groups: [gid_t]) -> Bool {
        for line in text.split(separator: "\n").dropFirst() {
            let parts = line.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 6, let id = UInt32(parts[3]), parts[5].split(separator: ",").contains("delete"),
                  parts[0] == "user" ? id == user : groups.contains(id) else { continue }
            return parts[4].split(separator: ",").first == "deny"
        }
        return false
    }
}
