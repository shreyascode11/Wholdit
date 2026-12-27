import Foundation

/// Finds out whether Homebrew keeps a program running, without starting `brew`.
enum HomebrewServices {
    private static let plain = Pattern(#"\A[A-Za-z0-9][A-Za-z0-9@._+\-]*\z"#)
    /// `/opt/homebrew/Cellar/mysql/26.7.0/bin/mysqld` → `mysql`
    static func formula(in path: String) -> String? {
        for cellar in ["/opt/homebrew/Cellar/", "/usr/local/Cellar/"] where path.hasPrefix(cellar) {
            guard let name = path.dropFirst(cellar.count).split(separator: "/").first.map(String.init) else { return nil }
            // It ends up in a command that the user pastes into Terminal, so only plain characters.
            return plain.first(in: name) == nil ? nil : name
        }
        return nil
    }

    /// Homebrew has used both of these file names.
    static func isService(_ formula: String, agents: String = NSHomeDirectory() + "/Library/LaunchAgents") -> Bool {
        ["homebrew.mxcl.", "sh.brew."].contains { FileManager.default.fileExists(atPath: "\(agents)/\($0)\(formula).plist") }
    }
}
