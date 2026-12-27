import Foundation

/// Groups raw scan rows into one entry per app, with only the evidence that was seen.
struct BlockerBuilder: Sendable {
    let resolver: ProcessResolver

    /// `app` is the app being asked about, if it is one. Its own files say nothing more than that it is running.
    func blockers(from rows: [OpenFileProcess], port: UInt16? = nil, app: String? = nil) -> [Blocker] {
        var order: [String] = []
        var groups: [String: [(ResolvedProcess, OpenFileProcess)]] = [:]
        for row in rows {
            guard let process = resolver.resolve(row.pid) else { continue } // it exited since the scan
            // An invisible copy is not the app that people see, so they are never one entry with one button.
            let key = process.isInvisible ? "invisible:\(process.quitTarget?.pid ?? row.pid)" : process.bundlePath ?? "pid:\(row.pid)"
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append((process, row))
        }
        return order.compactMap { key in
            guard let group = groups[key], let first = group.first?.0 else { return nil }
            var evidence: [Evidence] = []
            for (process, row) in group {
                for item in port.map({ [.listening(port: $0)] }) ?? row.files.map({ Self.evidence($0, process.identity) }) where !evidence.contains(item) {
                    evidence.append(item)
                }
            }
            if let app, key == ProcessGuard.standardized(app) { evidence = [.isRunning] }
            return Blocker(id: UUID(), displayName: first.displayName.isEmpty ? group[0].1.command : first.displayName, kind: first.kind,
                           processes: group.map(\.0.identity), evidence: evidence,
                           quitTarget: group.lazy.compactMap(\.0.quitTarget).first, host: first.host, bundlePath: first.bundlePath, isInvisible: first.isInvisible)
        }
    }

    private static func evidence(_ file: OpenFile, _ id: ProcessIdentity) -> Evidence {
        switch file.descriptor {
        case .workingFolder: .workingFolder(file.name)
        // lsof uses the same mark for program code and for mapped data files.
        case .mapped where file.name == id.executablePath: .runningFrom(file.name)
        case .mapped, .open: .openFile(file.name)
        }
    }

    /// The last part of the folder. `/` and the home folder say nothing about the project.
    static func projectName(workingFolder: String, home: String = NSHomeDirectory()) -> String? {
        let folder = ProcessGuard.standardized(workingFolder)
        return folder == "/" || folder == ProcessGuard.standardized(home) ? nil : AppPath.baseName(folder)
    }
}
