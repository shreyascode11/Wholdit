import SwiftUI
import WholditKit

extension PanelView {
    /// What works the processor the most. It measures only while this card is open.
    var heatCard: CardInfo {
        let state = heat.state, mood = state.mood
        func card(_ id: String, _ blockers: [Blocker] = []) -> CardInfo {
            CardInfo(id: "heat-\(id)", scene: SceneSpec(state.isWarm ? .warmMac : .mac, blockers, mood: mood), headline: Labels.heatHeadline(state), line: Labels.heatLine(state), note: state.note, back: { heat.back() }, processes: blockers.flatMap(\.processes))
        }
        let again = CardAction(Labels.checkAgain) { heat.check() }, done = CardAction(Labels.done) { heat.reset() }
        switch state {
        case .idle, .measuring:
            return card("measuring", state.use?.blocker.map { [$0] } ?? []).brief
        case .shown(let report, let picked, let note):
            let use = state.use, others = picked == nil ? report.uses.filter { $0.id != use?.id } : []
            // Only those that the headline names are in the picture.
            let named = use.map { [$0] } ?? (report.verdict == .pair ? Array(report.uses.prefix(2)) : [])
            var card = card(picked == nil ? "shown" : "one", named.compactMap(\.blocker))
            if note == nil, let hot = Labels.heatNote(report) { (card.note, card.noteWarns) = (hot, false) }
            if !others.isEmpty { card.list = AnyView(GroupSurface { ForEach(others, content: heatRow) }) }
            guard let blocker = use?.blocker, use?.quitTarget != nil else {
                card.main = again
                return card
            }
            let quit = CardAction(Labels.sensorQuit(blocker)) { heat.quit() }
            if blocker.canBeShown { (card.main, card.quiet) = (CardAction(Labels.show(blocker.displayName)) { heat.show() }, quit) } else { card.main = quit }
            (card.link, card.linkIsBelow) = (again, true)
            return card
        case .waiting(_, _, let blocker, let stage):
            return .waiting(blocker, stage, scene: card("", [blocker]).scene, text: Labels.heatLine(state) ?? "", panel: panel,
                            onShow: { heat.show($0) }, onStop: { heat.stopWaiting() }, onForce: { heat.forceQuit(userConfirmed: true) })
        case .released:
            var card = card("released"); (card.main, card.quiet) = (done, again); return card
        }
    }

    @ViewBuilder private func heatRow(_ use: HeatUse) -> some View {
        if let blocker = use.blocker {
            RowButton(name: Labels.heatName(use), detail: Labels.heatRowDetail(use)) { BlockerIcon(blocker: blocker, size: Theme.rowIcon) } run: { heat.open(use) }
        } else { GroupRow(name: Labels.heatName(use), detail: Labels.heatRowDetail(use)) { SymbolTile(symbol: "questionmark") } trailing: { EmptyView() } }
    }
}
