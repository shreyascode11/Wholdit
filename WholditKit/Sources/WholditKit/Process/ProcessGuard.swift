import Darwin
import Foundation

public enum Refusal: Sendable, Hashable {
    case specialProcess
    case wholditItself
    case otherUser
    case unknownPath
    case protectedBySystem
    case containerEngine
    case shell
    case partOfApp(String)
}

/// The list in docs/SAFETY.md. `ProcessActions` calls this itself, so a UI bug can't get around it.
public struct ProcessGuard: Sendable {
    let userID: uid_t
    let ownPID: pid_t

    public init() { self.init(userID: getuid(), ownPID: getpid()) }
    init(userID: uid_t, ownPID: pid_t) { self.userID = userID; self.ownPID = ownPID }

    static let protectedNames: Set<String> = [
        "finder", "dock", "windowserver", "loginwindow", "systemuiserver", "controlcenter", "mds", "mds_stores",
        "backupd", "coreaudiod", "launchd", "diskarbitrationd",
    ]
    static let engineNames: Set<String> = ["docker", "dockerd", "docker desktop", "orbstack", "orbstack helper", "colima", "limactl", "podman", "gvproxy", "vfkit", "krunkit"]
    static let engineApps: Set<String> = ["docker.app", "orbstack.app", "podman desktop.app", "rancher desktop.app"]
    static let protectedFolders = ["/system/", "/usr/libexec/", "/usr/sbin/", "/sbin/"]
    static let userAppFolders = [
        "/system/applications/",
        "/system/cryptexes/app/system/applications/",
        "/system/volumes/preboot/cryptexes/app/system/applications/",
    ]

    /// `nil` means it may be asked to quit.
    public func refusal(for id: ProcessIdentity) -> Refusal? {
        // Zero and negative numbers address whole groups of processes.
        if id.pid <= 1 { return .specialProcess }
        if id.pid == ownPID { return .wholditItself }
        if id.userID != userID { return .otherUser }
        guard id.executablePath.hasPrefix("/") else { return .unknownPath }
        // Check the path as given and with symlinks resolved. Either one is enough to refuse.
        for path in [Self.standardized(id.executablePath), Self.resolved(id.executablePath)] {
            if Self.isSystemPath(path) { return .protectedBySystem }
            let name = AppPath.baseName(path).lowercased()
            if Self.protectedNames.contains(name) { return .protectedBySystem }
            let app = AppPath.outermostApp(in: path).map { AppPath.baseName($0).lowercased() }
            if Self.engineNames.contains(name) || name.hasPrefix("com.docker.") || app.map(Self.engineApps.contains) == true { return .containerEngine }
        }
        return nil
    }

    static func isSystemPath(_ path: String) -> Bool {
        // The Mac's disk ignores case, so the comparison does too.
        let p = path.lowercased()
        if userAppFolders.contains(where: p.hasPrefix) { return false }
        return protectedFolders.contains(where: p.hasPrefix)
    }

    /// Removes `..`, and the prefix that is only another spelling of the normal disk.
    static func standardized(_ path: String) -> String {
        var parts: [Substring] = []
        for part in path.split(separator: "/") where part != "." {
            if part == ".." { _ = parts.popLast() } else { parts.append(part) }
        }
        let p = "/" + parts.joined(separator: "/"), data = "/System/Volumes/Data/"
        return p.lowercased().hasPrefix(data.lowercased()) ? "/" + p.dropFirst(data.count) : p
    }

    /// Resolves as much of the path as still exists.
    static func resolved(_ path: String) -> String {
        var head = path, tail: [String] = []
        while head.count > 1 {
            if let real = realpath(head, nil) {
                defer { free(real) }
                return standardized(([String(cString: real)] + tail).joined(separator: "/"))
            }
            tail.insert(AppPath.baseName(head), at: 0)
            head = (head as NSString).deletingLastPathComponent
        }
        return standardized(path)
    }
}
