import Foundation
import WholditKit

/// Read-only debug tool. It never quits, unlocks or ejects anything.
@main struct CLI {
    static func main() async {
        let arguments = CommandLine.arguments.dropFirst()
        let inspector = OpenFileInspector()
        switch (arguments.first, arguments.dropFirst().first, arguments.count) {
        case ("inspect", let path?, 2): show(await inspector.inspect(URL(fileURLWithPath: path)))
        case ("port", let text?, 2):
            guard let port = UInt16(text), port > 0 else { fail(Sentences.notAPort) }
            show(await inspector.inspect(port: port))
        default: fail("usage: wholdit-cli inspect <path>\n       wholdit-cli port <number>")
        }
    }

    static func show(_ diagnosis: Diagnosis) {
        for finding in diagnosis.findings {
            print(Sentences.describe(finding))
            guard case .heldBy(let blocker) = finding.reason else { continue }
            for p in blocker.processes { print("    \(p.pid)  \(Sentences.clean(p.executablePath))") }
            print("    may be asked to quit: \(blocker.quitTarget.map { "yes (\($0.pid))" } ?? "no")")
        }
        if let note = Sentences.completeness(diagnosis) { print(note) }
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(2)
    }
}
