import Foundation

/// The Trash can't be opened without Full Disk Access, but macOS does say which files in it are open.
public enum Trash {
    public static let folder = URL(fileURLWithPath: NSHomeDirectory() + "/.Trash", isDirectory: true)
    /// What Finder calls it here: "Bin" in Britain, India and Australia.
    static let name: String = {
        let finder = Bundle(path: "/System/Library/CoreServices/Finder.app")?.localizations ?? []
        return name(for: Bundle.preferredLocalizations(from: finder, forPreferences: Locale.preferredLanguages).first)
    }()
    static func name(for finderLanguage: String?) -> String { ["en_GB", "en_IN", "en_AU"].contains(finderLanguage) ? "Bin" : "Trash" }
    public static func isTrash(_ url: URL) -> Bool { url.standardizedFileURL.path == folder.standardizedFileURL.path }

    /// Something in the Trash, but not the Trash itself: the user's own, the one of iCloud Drive, or the one on another drive.
    public static func contains(_ path: String) -> Bool { contains(path, home: NSHomeDirectory(), user: getuid()) }
    static func contains(_ path: String, home: String, user: uid_t) -> Bool {
        let path = ProcessGuard.standardized(path), home = ProcessGuard.standardized(home)
        if path.hasPrefix(home + "/.Trash/") { return true }
        if path.hasPrefix(home + "/Library/Mobile Documents/") { return path.contains("/.Trash/") }
        let parts = path.split(separator: "/", maxSplits: 4)
        return parts.count == 5 && parts[0] == "Volumes" && parts[2] == ".Trashes" && parts[3] == String(user)
    }
}
