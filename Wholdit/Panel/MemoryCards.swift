import SwiftUI
import WholditKit

extension PanelView {
    /// Whether the memory is full, and who has the most. It looks only while this card is open.
    var memoryCard: CardInfo {
        let state = memory.state, mood = state.mood
        func card(_ id: String, _ blockers: [Blocker] = []) -> CardInfo {
            CardInfo(id: "memory-\(id)", scene: SceneSpec(.mac, blockers, mood: mood), headline: Labels.memoryHeadline(state), line: Labels.memoryLine(state), note: state.note, back: { memory.back() }, processes: blockers.flatMap(\.processes))
        }
        let again = CardAction(Labels.checkAgain) { memory.check() }, done = CardAction(Labels.done) { memory.reset() }
        switch state {
        case .idle, .measuring:
            return card("measuring", state.use?.blocker.map { [$0] } ?? []).brief
        case .shown(let report, nil, _):
            var card = card("shown", report.uses.compactMap(\.blocker))
            if !report.uses.isEmpty { card.list = AnyView(GroupSurface { ForEach(report.uses, content: memoryRow) }) }
            if report.pressure == .normal {
                (card.main, card.quiet) = (done, again)
                (card.link, card.linkIsBelow) = (CardAction(Labels.slowAnyway) { memory.reset(); heat.check() }, true)
            } else { card.main = again }
            return card
        case .shown(_, let use?, _):
            var card = card("one", use.blocker.map { [$0] } ?? [])
            guard let blocker = use.blocker, use.quitTarget != nil else {
                card.main = again
                return card
            }
            let quit = CardAction(Labels.sensorQuit(blocker)) { memory.quit() }
            if blocker.canBeShown { (card.main, card.quiet) = (CardAction(Labels.show(blocker.displayName)) { memory.show() }, quit) } else { card.main = quit }
            return card
        case .waiting(_, _, let blocker, let stage):
            return .waiting(blocker, stage, scene: card("", [blocker]).scene, text: Labels.memoryLine(state) ?? "", panel: panel,
                            onShow: { memory.show($0) }, onStop: { memory.stopWaiting() }, onForce: { memory.forceQuit(userConfirmed: true) })
        case .released:
            var card = card("released"); (card.main, card.quiet) = (done, again); return card
        }
    }

    @ViewBuilder private func memoryRow(_ use: MemoryUse) -> some View {
        if let blocker = use.blocker {
            RowButton(name: Labels.memoryName(use), detail: Labels.memoryRowDetail(use)) { BlockerIcon(blocker: blocker, size: Theme.rowIcon) } run: { memory.open(use) }
        } else { GroupRow(name: Labels.memoryName(use), detail: Labels.memoryRowDetail(use)) { SymbolTile(symbol: "questionmark") } trailing: { EmptyView() } }
    }
}
