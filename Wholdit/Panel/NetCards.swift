import SwiftUI
import WholditKit

extension PanelView {
    /// Who uses the internet. It measures only while this card is open.
    var netCard: CardInfo {
        let state = net.state, mood = state.mood
        func card(_ id: String, _ blockers: [Blocker] = []) -> CardInfo {
            CardInfo(id: "net-\(id)", scene: SceneSpec(.wifi, blockers, mood: mood), headline: Labels.netHeadline(state), line: Labels.netLine(state), note: state.note, back: { net.back() }, processes: blockers.flatMap(\.processes))
        }
        let again = CardAction(Labels.checkAgain) { net.check() }, done = CardAction(Labels.done) { net.reset() }
        switch state {
        case .idle, .measuring:
            return card("measuring", state.use?.blocker.map { [$0] } ?? []).brief
        case .shown(let report, let picked, let note):
            let use = state.use, others = picked == nil ? report.uses.filter { $0.id != use?.id } : []
            // Without a clear leader, both that are named are in the picture.
            var card = card(picked == nil ? "shown" : "one", use.map { $0.blocker.map { [$0] } ?? [] } ?? report.uses.prefix(2).compactMap(\.blocker))
            if note == nil, let vpn = Labels.netNote(report) { (card.note, card.noteWarns) = (vpn, false) }
            if !others.isEmpty { card.list = AnyView(GroupSurface { ForEach(others, content: netRow) }) }
            guard let blocker = use?.blocker, blocker.quitTarget != nil else {
                card.main = again
                return card
            }
            let quit = CardAction(Labels.sensorQuit(blocker)) { net.quit() }
            if blocker.canBeShown { (card.main, card.quiet) = (CardAction(Labels.show(blocker.displayName)) { net.show() }, quit) } else { card.main = quit }
            (card.link, card.linkIsBelow) = (again, true)
            return card
        case .waiting(_, _, let blocker, let stage):
            return .waiting(blocker, stage, scene: card("", [blocker]).scene, text: Labels.netLine(state) ?? "", panel: panel,
                            onShow: { net.show($0) }, onStop: { net.stopWaiting() }, onForce: { net.forceQuit(userConfirmed: true) })
        case .released:
            var card = card("released"); (card.main, card.quiet) = (done, again); return card
        }
    }

    @ViewBuilder private func netRow(_ use: NetUse) -> some View {
        if let blocker = use.blocker {
            RowButton(name: Labels.netName(use), detail: Labels.netRowDetail(use)) { BlockerIcon(blocker: blocker, size: Theme.rowIcon) } run: { net.open(use) }
        } else { GroupRow(name: Labels.netName(use), detail: Labels.netRowDetail(use)) { SymbolTile(symbol: "questionmark") } trailing: { EmptyView() } }
    }
}
