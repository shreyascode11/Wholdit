import SwiftUI
import WholditKit

extension PanelView {
    /// Everything the panel shows about a browser that plays sound: which tab it is, and the ways to stop it.
    var soundCard: CardInfo {
        let mood = sounds.state.mood
        func scene(_ maker: SoundMaker) -> SceneSpec { SceneSpec(.speaker, maker.blocker.map { [$0] } ?? [], mood: mood) }
        func quit(_ maker: SoundMaker) -> CardAction { CardAction(Labels.quitBrowser(maker)) { sounds.quit() } }
        let back = { sounds.reset() }
        switch sounds.state {
        case .idle: return startCard
        case .needsPermission(let maker):
            return CardInfo(id: "sound-permission", scene: scene(maker), headline: Labels.tabPermissionHeadline, line: Labels.tabPermission(maker),
                            list: AnyView(Text(Labels.permissionHint(hasAsked: sounds.hasAsked)).font(Theme.detail).foregroundStyle(Theme.quiet).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)),
                            main: CardAction(Labels.givePermission) { sounds.givePermission() }, back: back, menu: [quit(maker)])
        case .looking(let maker):
            return CardInfo(id: "sound-looking", scene: SceneSpec(.speaker, mood: mood), headline: Labels.lookingForTab, line: Labels.inBrowser(maker), back: back).brief
        case .tabs(let maker, let note) where maker.tabs.isEmpty:
            return CardInfo(id: "sound-none", scene: scene(maker), headline: Labels.browserHeadline(maker), line: Labels.noTabFound, note: note, main: CardAction(Labels.checkAgain) { sounds.checkAgain() }, back: back, menu: [quit(maker)])
        case .tabs(let maker, let note):
            var card = CardInfo(id: "sound-tabs", scene: scene(maker), headline: Labels.tabsPlaying(maker.tabs), line: Labels.severalTabs, note: note, back: back, menu: [quit(maker)])
            guard maker.tabs.count == 1, let tab = maker.tabs.first else { card.list = AnyView(list(maker.tabs)); return card }
            let show = CardAction(Labels.showTab) { sounds.showTab(tab) }, close = CardAction(Labels.closeTab) { sounds.stop(tab, by: .close) }
            card.line = Labels.tabIn(maker)
            card.quiet = show
            // The gentlest thing that works comes first.
            if sounds.canPause(maker) { card.main = CardAction(Labels.pauseTab) { sounds.stop(tab, by: .pause) } } else if tab.canMute { card.main = CardAction(Labels.muteTab) { sounds.stop(tab, by: .mute) } }
            if card.main != nil { if !tab.isPinned { card.menu.insert(close, at: 0) } } else if !tab.isPinned { card.main = close } else { (card.quiet, card.main) = (nil, show) }
            return card
        case .working(let maker, let action): return CardInfo(id: "sound-working", scene: scene(maker), headline: Labels.working(action), line: Labels.inBrowser(maker)).brief
        case .waiting(let blocker, let stage):
            return .waiting(blocker, stage, scene: SceneSpec(.speaker, [blocker], mood: mood), text: Labels.waitingForBrowser(blocker, stage), panel: panel,
                            onShow: { sounds.show($0) }, onStop: back, onForce: { sounds.forceQuit(userConfirmed: true) })
        case .stopped(let result):
            return CardInfo(id: "sound-stopped", scene: SceneSpec(.speaker, mood: mood), headline: Labels.stopped(result), line: Labels.stoppedText(result), main: CardAction(Labels.done, back))
        }
    }

    /// The buttons stand under the name, because the name is what tells the tabs apart.
    private func list(_ tabs: [PlayingTab]) -> some View {
        GroupSurface {
            LongList(count: tabs.count) {
                ForEach(tabs) { tab in
                    VStack(alignment: .leading, spacing: Theme.tight + 2) {
                        Text(Labels.tabTitle(tab)).lineLimit(2).help(Labels.tabTitle(tab))
                        RowButtons {
                            if tab.canMute { Button(Labels.mute) { sounds.stop(tab, by: .mute) }.accessibilityLabel(Labels.tabButtonSpoken(Labels.mute, tab)) }
                            else { Button(Labels.showIt) { sounds.showTab(tab) }.accessibilityLabel(Labels.tabButtonSpoken(Labels.showIt, tab)) }
                            if !tab.isPinned { Button(Labels.closeIt) { sounds.stop(tab, by: .close) }.accessibilityLabel(Labels.tabButtonSpoken(Labels.closeIt, tab)) }
                        }
                    }
                    .padding(.vertical, Theme.tight * 2).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).lined()
                }
            }
        }
    }
}
