import SwiftUI
import WholditKit

extension PanelView {
    /// Everything the panel shows about one app that jumped to the front.
    var focusCard: CardInfo {
        let mood = focus.state.mood
        switch focus.state {
        case .idle: return startCard
        case .shown(let jump, let note):
            var card = CardInfo(id: "focus-shown", scene: SceneSpec(.mac, [jump.blocker], mood: mood), headline: Labels.focusHeadline(jump), line: Labels.focusExplain(jump), note: note,
                                back: { focus.reset() }, processes: jump.blocker.processes)
            if let app = jump.quitTarget {
                card.main = CardAction(Labels.quitJumper(jump)) { focus.quit() }
                if jump.blocker.kind == .app { card.quiet = CardAction(Labels.show(jump.blocker.displayName)) { focus.show(app) } }
            } else { card.main = CardAction(Labels.done) { focus.reset() } }
            return card
        case .waiting(let jump, let stage):
            return .waiting(jump.blocker, stage, scene: SceneSpec(.mac, [jump.blocker], mood: mood), text: Labels.waitingForJumper(jump.blocker, stage), panel: panel,
                            onShow: { focus.show($0) }, onStop: { focus.stopWaiting() }, onForce: { focus.forceQuit(userConfirmed: true) })
        case .closed(let name):
            return CardInfo(id: "focus-closed", scene: SceneSpec(.mac, mood: mood), headline: Labels.sleepReleasedHeadline(name), line: Labels.jumperClosed, main: CardAction(Labels.done) { focus.reset() })
        }
    }
}
