import SwiftUI
import WholditKit

/// Everything the panel shows about a browser that plays sound: which tab it is, and the ways to stop it.
struct SoundCard: View {
    let sounds: SoundModel

    var body: some View {
        switch sounds.state {
        case .idle: EmptyView()
        case .needsPermission(let maker):
            headline(Labels.tabPermissionHeadline)
            explained(maker, Labels.tabPermission(maker))
            Text(Labels.permissionHint).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            Actions { backAndQuit(maker) } main: { Button(Labels.givePermission) { sounds.givePermission() } }
        case .looking: Message(title: Labels.lookingForTab, isBusy: true)
        case .tabs(let maker, let note): tabs(maker, note)
        case .working(_, let action): Message(title: Labels.working(action), isBusy: true)
        case .waiting(let blocker, let stage):
            WaitingCard(blocker: blocker, stage: stage, text: Labels.waitingForBrowser(blocker, stage),
                        onShow: { sounds.show($0) }, onStop: { sounds.reset() }, onForce: { sounds.forceQuit(userConfirmed: true) }).id(blocker.id)
        case .stopped(let result):
            Message(title: Labels.stopped(result), text: Labels.stoppedText(result))
            Actions { EmptyView() } main: { Button(Labels.done) { sounds.reset() } }
        }
    }

    @ViewBuilder private func tabs(_ maker: SoundMaker, _ note: String?) -> some View {
        if maker.tabs.isEmpty {
            headline(Labels.soundName(maker))
            if let note { NoteLine(text: note) }
            explained(maker, Labels.noTabFound(maker))
            Actions { backAndQuit(maker) } main: { Button(Labels.checkAgain) { sounds.checkAgain() } }
        } else if maker.tabs.count == 1, let tab = maker.tabs.first {
            HStack(alignment: .top, spacing: Theme.gap) {
                if let blocker = maker.blocker { BlockerIcon(blocker: blocker) }
                VStack(alignment: .leading, spacing: Theme.tight) {
                    headline(Labels.tabsPlaying(maker.tabs)).lineLimit(3).help(Labels.tabTitle(tab))
                    Text(Labels.tabIn(maker)).foregroundStyle(Theme.quiet)
                }
            }
            if let note { NoteLine(text: note) }
            VStack(alignment: .leading, spacing: Theme.tight * 2) {
                let canPause = sounds.canPause(maker)
                Actions {
                    if !tab.isPinned, canPause || tab.canMute { Button(Labels.closeTab) { sounds.stop(tab, by: .close) } }
                    if canPause || tab.canMute || !tab.isPinned { Button(Labels.showTab) { sounds.showTab(tab) } }
                } main: {
                    if canPause { Button(Labels.pauseTab) { sounds.stop(tab, by: .pause) } } else if tab.canMute { Button(Labels.muteTab) { sounds.stop(tab, by: .mute) } }
                    else if !tab.isPinned { Button(Labels.closeTab) { sounds.stop(tab, by: .close) } } else { Button(Labels.showTab) { sounds.showTab(tab) } }
                }
                RowButtons { backAndQuit(maker) }
            }
        } else {
            headline(Labels.tabsPlaying(maker.tabs))
            if let note { NoteLine(text: note) }
            explained(maker, Labels.severalTabs)
            GroupSurface {
                LongList(count: maker.tabs.count) {
                    GroupRows(items: maker.tabs, shown: .infinity) { tab in
                        GroupRow(name: Labels.tabTitle(tab), nameLines: 2) { EmptyView() } trailing: {
                            HStack(spacing: Theme.tight * 2) {
                                if tab.canMute { Button(Labels.mute) { sounds.stop(tab, by: .mute) }.accessibilityLabel(Labels.tabButtonSpoken(Labels.mute, tab)) }
                                else { Button(Labels.showIt) { sounds.showTab(tab) }.accessibilityLabel(Labels.tabButtonSpoken(Labels.showIt, tab)) }
                                if !tab.isPinned { Button(Labels.closeIt) { sounds.stop(tab, by: .close) }.accessibilityLabel(Labels.tabButtonSpoken(Labels.closeIt, tab)) }
                            }
                            .buttonStyle(PanelButtonStyle()).fixedSize()
                        }
                    }
                }
            }
            RowButtons { backAndQuit(maker) }
        }
    }

    private func headline(_ text: String) -> some View { Text(text).font(Theme.headline).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
    private func explained(_ maker: SoundMaker, _ text: String) -> some View {
        HStack(alignment: .top, spacing: Theme.gap) {
            if let blocker = maker.blocker { BlockerIcon(blocker: blocker) }
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
    @ViewBuilder private func backAndQuit(_ maker: SoundMaker) -> some View {
        Button(Labels.back) { sounds.reset() }
        Button(Labels.quitBrowser(maker)) { sounds.quit() }
    }
}
