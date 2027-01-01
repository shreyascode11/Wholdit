import Foundation
import WholditKit

/// Read-only debug tool. It never quits, unlocks or ejects anything.
@main struct CLI {
    static func main() async {
        let arguments = CommandLine.arguments.dropFirst()
        let inspector = FileInspector()
        switch (arguments.first, arguments.dropFirst().first, arguments.count) {
        case ("inspect", let path?, 2): show(await inspector.inspect(URL(fileURLWithPath: path)))
        case ("port", let text?, 2):
            guard let port = UInt16(text), port > 0 else { fail(Sentences.notAPort) }
            show(await PortInspector().check(port))
        case ("ports", nil, 1):
            let list = await PortInspector().list()
            for r in list.mine + list.system { print("\(r.port)  \([Labels.portRow(r), Labels.portRowDetail(r)].compactMap { $0 }.joined(separator: " / "))") }
            if !list.isReliable { print(Labels.portsFailed) }
        case ("awake", nil, 1):
            let report = await SleepInspector().look()
            for h in report.mine + report.system { print("\(Labels.sleepHeadline(h)). \(Labels.sleepRowDetail(h))\(h.blocker.quitTarget == nil ? "" : "  [\(Labels.sleepQuit(h))]")") }
            if !report.isReliable { print(Labels.sleepFailed) } else if let note = Labels.sleepNote(report) { print(note) }
        case ("hidden", nil, 1):
            let report = await HiddenInspector().look()
            for a in report.apps { print("\(Labels.hiddenHeadline(a.blocker)). \(Labels.hiddenRowDetail(a))  [\(Labels.quitHidden(a.blocker)), \(a.blocker.quitTarget.map { String($0.pid) } ?? "-")]") }
            if !report.isReliable { print(Labels.hiddenFailed) } else if report.apps.isEmpty { print(Labels.noneHidden) }
            if let ended = Labels.hiddenEnded(report) { print(ended) }
        case ("sensors", nil, 1):
            let report = await SensorInspector().look()
            for u in report.uses { print("\(Labels.sensorName(u)). \(Labels.sensorRowDetail(u))\(u.blocker?.quitTarget.map { "  [\($0.pid)]" } ?? "")") }
            if let line = Labels.sensorsLine(report) { print(line) }
        case ("shortcuts", nil, 1):
            let state = ShortcutState.shown(await ShortcutInspector().check(), note: nil)
            print("\(Labels.shortcutHeadline(state)). \(Labels.shortcutLine(state) ?? "")")
        case ("internet", nil, 1):
            let report = await NetInspector().look(), state = NetState.shown(report, nil, note: nil)
            print("\(Labels.netHeadline(state)). " + [Labels.netLine(state), Labels.netNote(report)].compactMap { $0 }.joined(separator: " "))
            for u in report.uses { print("\(Labels.netName(u)): \(Labels.netRowDetail(u))\(u.blocker?.quitTarget.map { "  [\($0.pid)]" } ?? "")") }
        case ("heat", nil, 1):
            let report = await HeatInspector().look(), state = HeatState.shown(report, nil, note: nil)
            print("\(Labels.heatHeadline(state)). " + [Labels.heatNote(report), Labels.heatLine(state)].compactMap { $0 }.joined(separator: " "))
            for u in report.uses { print("\(Labels.heatName(u)): \(Labels.heatRowDetail(u))\(u.quitTarget.map { "  [\($0.pid)]" } ?? "")") }
        case ("memory", nil, 1):
            let report = await MemoryInspector().look(), state = MemoryState.shown(report, nil, note: nil)
            print("\(Labels.memoryHeadline(state)). \(Labels.memoryLine(state) ?? "")")
            for u in report.uses { print("\(Labels.memoryName(u)): \(Labels.memoryRowDetail(u))\(u.quitTarget.map { "  [\($0.pid)]" } ?? "")") }
        case ("trash", nil, 1): show(await inspector.inspectTrash())
        case ("sounds", nil, 1):
            let sounds = SoundModel()
            sounds.refresh()
            for _ in 0..<100 where sounds.report == nil { try? await Task.sleep(for: .milliseconds(100)) }
            for m in sounds.report?.makers ?? [] { print("\(Labels.soundName(m)): \(Labels.soundDetail(m))") }
            if sounds.report?.isReliable != true { print(Labels.soundFailed) }
        default: fail("usage: wholdit-cli inspect <path>\n       wholdit-cli port <number>\n       wholdit-cli ports\n       wholdit-cli awake\n       wholdit-cli sounds\n       wholdit-cli hidden\n       wholdit-cli sensors\n       wholdit-cli shortcuts\n       wholdit-cli internet\n       wholdit-cli heat\n       wholdit-cli memory\n       wholdit-cli trash")
        }
    }

    static func show(_ report: PortReport) {
        for holder in report.holders {
            print(Sentences.describe(holder, port: report.port))
            if let hint = Labels.explain(holder) { print("    \(hint)") }
            for p in holder.blocker.processes { print("    \(p.pid)  \(Sentences.clean(p.executablePath))") }
            print("    may be asked to quit: \(holder.advice == .quit ? "yes" : "no")")
        }
        if let note = Sentences.completeness(report) { print(note) }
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
