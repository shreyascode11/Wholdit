import SwiftUI
import WholditKit

extension PanelView {
    /// Everything the panel shows about one port.
    var portCard: CardInfo {
        let mood = ports.mood, back = { ports.reset() }
        switch ports.state {
        case .idle: return startCard
        case .checking(let port):
            return CardInfo(id: "port-looking", scene: SceneSpec(.port(port), mood: mood), headline: Labels.checking(port), line: Labels.fileProgress(nil), back: back)
        case .held(let report): return held(report)
        case .waiting(let report, let holder, let stage):
            return .waiting(holder.blocker, stage, scene: SceneSpec(.port(report.port), [holder.blocker], mood: mood), text: Labels.waiting(holder, stage), panel: panel,
                            onShow: { ports.show($0) }, onStop: { ports.stopWaiting() }, onForce: { ports.forceQuit(holder, userConfirmed: true) })
        case .free(let port):
            return CardInfo(id: "port-free", scene: SceneSpec(.port(port), mood: mood), headline: Labels.portFree(port), line: Labels.portReady, main: CardAction(Labels.done, back))
        case .clearing(let port):
            return CardInfo(id: "port-clearing", scene: SceneSpec(.port(port), mood: mood), headline: Labels.notSureYet, line: Sentences.clearing(port), main: CardAction(Labels.checkAgain) { ports.check(port) }, back: back)
        }
    }

    private func held(_ report: PortReport) -> CardInfo {
        var card = CardInfo(id: "port-held", scene: SceneSpec(.port(report.port), report.holders.map(\.blocker), mood: ports.mood), headline: Labels.portHeadline(report), line: Labels.line(report), note: report.note,
                            back: { ports.reset() }, processes: report.holders.flatMap(\.blocker.processes))
        let again = CardAction(Labels.checkAgain) { ports.check(report.port) }
        guard report.holders.count == 1, let only = report.holders.first else {
            card.main = again
            if !report.holders.isEmpty { card.list = AnyView(LongList(count: report.holders.count, most: 3) { list(report) }) }
            return card
        }
        if let command = Labels.command(only.advice) { card.list = AnyView(CommandText(command: command)) }
        guard let fix = fix(only, report, isOnlyOne: true) else { card.main = again; return card }
        card.main = fix
        card.quiet = show(only) ?? again
        if show(only) != nil { card.menu = [again] }
        return card
    }

    private func fix(_ holder: PortHolder, _ report: PortReport, isOnlyOne: Bool) -> CardAction? {
        switch holder.advice {
        case .quit: CardAction(Labels.free(holder, port: report.port, isOnlyOne: isOnlyOne)) { ports.quit(holder) }
        case .airPlay: CardAction(Labels.openSettings) { NSWorkspace.shared.open(Labels.airPlaySettings) }
        case .brewService: CardAction(panel.copied == holder.id ? Labels.copied : Labels.copyCommand) { Labels.command(holder.advice).map { panel.copy($0, for: holder.id) } }
        case .container, .otherUser, .system, .closeYourself: nil
        }
    }
    private func show(_ holder: PortHolder) -> CardAction? {
        guard holder.blocker.kind == .app, let app = holder.blocker.quitTarget else { return nil }
        return CardAction(Labels.show(holder.blocker.displayName)) { ports.show(app) }
    }

    private func list(_ report: PortReport) -> some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            ForEach(report.holders) { holder in
                ListRow(text: Sentences.describe(holder, port: report.port), more: Labels.explain(holder), command: Labels.command(holder.advice)) { BlockerIcon(blocker: holder.blocker) } buttons: {
                    if let fix = fix(holder, report, isOnlyOne: false) { Button(fix.title, action: fix.run) }
                    if let show = show(holder) { Button(show.title, action: show.run) }
                }
            }
        }
    }
}
