import Foundation

enum AppPath {
    /// `/Applications/Google Chrome.app/…/Helper.app/…` → `/Applications/Google Chrome.app`
    static func outermostApp(in path: String) -> String? {
        var parts: [Substring] = []
        for part in path.split(separator: "/", omittingEmptySubsequences: false) {
            parts.append(part)
            if part.lowercased().hasSuffix(".app"), part.count > 4 { return parts.joined(separator: "/") }
        }
        return nil
    }
    static func isNested(_ bundlePath: String) -> Bool { outermostApp(in: bundlePath) != bundlePath }
    static func appName(_ bundlePath: String) -> String { String(baseName(bundlePath).dropLast(4)) }
    static func baseName(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? "" }
}

/// Colima forwards container ports with a plain `ssh`. Ending it would cut off every container.
enum ContainerTunnel {
    static func matches(_ id: ProcessIdentity, _ processes: any ProcessInspecting) -> Bool {
        AppPath.baseName(id.executablePath) == "ssh" && processes.arguments(of: id.pid).contains { $0.contains("/.colima/") || $0.contains("/.lima/") }
    }
}

enum ProcessNames {
    static let shells: Set<String> = ["zsh", "bash", "sh", "dash", "fish", "tcsh", "csh", "ksh", "nu", "pwsh"]

    /// Gatekeeper. It can hold a disk image after an app was opened from it.
    static let securityCheck = "macOS's security check"

    static let webHelper = "com.apple.WebKit."

    static func isShell(_ path: String) -> Bool { shells.contains(AppPath.baseName(path).lowercased()) }

    /// Tools that run someone's project. Their parent app is only where they were started.
    static func devTool(_ path: String) -> String? {
        let base = AppPath.baseName(path).lowercased()
        // python, python3, python3.13, and the "Python" inside Python.app
        if base.hasPrefix("python"), base.dropFirst(6).allSatisfy({ $0.isNumber || $0 == "." }) { return "Python" }
        return ["node": "Node", "bun": "Bun", "deno": "Deno", "ruby": "Ruby", "java": "Java", "php": "PHP", "perl": "Perl"][base]
    }

    /// Small macOS tools that are gone by the time anyone asks. Known only by the name in the log.
    static func soundTool(_ name: String) -> String? { ["screencapture": "Screenshot"][name] }

    /// Only for executables in macOS's own folders. Anyone can name a file "mds".
    static func system(_ base: String) -> String? {
        if base.hasPrefix(webHelper) { return "A web page" }
        return switch base.lowercased() {
        case "mds", "mds_stores", "mdworker", "mdworker_shared", "mdsync": "Spotlight"
        case "backupd": "Time Machine"
        case "syspolicyd", "xprotectservice": securityCheck
        case "bluetoothd": "Bluetooth"
        case "coreaudiod": "Sound"
        case "softwareupdated": "Software Update"
        case "sharingd": "AirDrop"
        case "controlcenter": "Control Center"
        case "usernotificationcenter", "coreservicesuiagent": "A macOS message"
        case "securityagent": "A macOS password window"
        case "quicklookuiservice", "quicklookd", "quicklooksatellite": "Quick Look"
        default: nil
        }
    }
}
