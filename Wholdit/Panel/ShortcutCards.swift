import AppKit
import SwiftUI
import WholditKit

extension PanelView {
    /// Wholdit comes to the front for it: password fields let go then, and what is stuck doesn't. Afterwards the user's app gets the front back.
    func checkShortcuts() {
        let before = NSWorkspace.shared.frontmostApplication
        shortcuts.check(comeToFront: { [panel] in
            panel.stayInFront(for: 2)
            comeToFront()
        }, goBack: { [panel] in
            guard NSApp.isActive, let before, before != .current, !before.isTerminated else { return }
            panel.stayInFront()
            before.activate(options: [])
        })
    }

    @ViewBuilder var shortcutRow: some View {
        if let holder = shortcuts.stuck {
            RowButton(name: Labels.shortcutRowName(holder), detail: Labels.shortcutRowDetail(holder)) {
                if let blocker = holder.blocker { BlockerIcon(blocker: blocker, size: Theme.rowIcon) } else { SymbolTile(symbol: "command", tint: .dark) }
            } run: { shortcuts.open() }
        }
    }

    var shortcutCard: CardInfo {
        let state = shortcuts.state, mood = state.mood
        func card(_ id: String, _ blocker: Blocker? = nil, isStuck: Bool = false) -> CardInfo {
            CardInfo(id: "shortcut-\(id)", scene: SceneSpec(.key(isDown: isStuck), blocker.map { [$0] } ?? [], mood: mood), headline: Labels.shortcutHeadline(state), line: Labels.shortcutLine(state), note: state.note,
                     back: { shortcuts.reset() }, menu: [CardAction(Labels.refresh, checkShortcuts)], processes: blocker?.processes ?? [])
        }
        let done = CardAction(Labels.done) { shortcuts.reset() }
        switch state {
        case .idle, .looking:
            var card = card("looking").brief
            card.menu = []
            return card
        case .shown(.free, _):
            var card = card("free"); card.main = done; return card
        case .shown(.inFront(let blocker, let stillOn), _):
            // While it's still on, that app is only the one in front. Its icon would say more than is known.
            var card = card(stillOn ? "in-front" : "was-in-front", stillOn ? nil : blocker)
            card.main = stillOn ? CardAction(Labels.checkAgain, checkShortcuts) : done
            return card
        case .shown(.stuck(let holder), _):
            var card = card("stuck", holder.blocker, isStuck: true)
            let quit = holder.blocker.flatMap { b in shortcuts.quitTarget.map { _ in CardAction(Labels.sensorQuit(b)) { shortcuts.quit() } } }
            if let blocker = holder.blocker, blocker.canBeShown, blocker.quitTarget != nil {
                (card.main, card.quiet) = (CardAction(Labels.show(blocker.displayName)) { shortcuts.show() }, quit)
            } else if case .unnamed = holder { card.main = CardAction(Labels.checkAgain, checkShortcuts) } else { card.main = quit ?? done }
            return card
        case .waiting(let blocker, let stage):
            return .waiting(blocker, stage, scene: card("", blocker, isStuck: true).scene, text: Labels.shortcutLine(state) ?? "", panel: panel,
                            onShow: { shortcuts.show($0) }, onStop: { shortcuts.stopWaiting() }, onForce: { shortcuts.forceQuit(userConfirmed: true) })
        case .checking(let blocker):
            return card("checking", blocker, isStuck: true).brief
        case .released:
            var card = card("released"); card.main = done; return card
        }
    }
}
