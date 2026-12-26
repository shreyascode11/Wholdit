import SwiftUI
import WholditKit

/// Part of the start screen: which app just used the speakers. Nothing is stopped from the list.
struct SoundSection: View {
    let sounds: SoundModel
    let most: Int

    var body: some View {
        SectionGroup(title: Labels.whoMadeSound) {
            if let report = sounds.report {
                GroupRows(items: Array(report.makers.prefix(most)), shown: .infinity) { maker in
                    GroupRow(name: Labels.soundName(maker), detail: Labels.soundDetail(maker)) {
                        icon(maker)
                    } trailing: {
                        if maker.browser != nil {
                            Button(Labels.stopSound) { sounds.open(maker) }.buttonStyle(PanelButtonStyle()).accessibilityLabel(Labels.stopSoundSpoken(maker))
                        } else if maker.notificationApp != nil {
                            Button(Labels.notificationSettings) { sounds.openNotificationSettings(maker) }.buttonStyle(PanelButtonStyle()).accessibilityLabel(Labels.soundButtonSpoken(maker))
                        } else if maker.showTarget != nil {
                            Button(Labels.showIt) { sounds.show(maker) }.buttonStyle(PanelButtonStyle()).accessibilityLabel(Labels.soundButtonSpoken(maker))
                        }
                    }
                }
                if let remark = Labels.soundRemark(report) { GroupNote(remark) }
                if !report.isReliable { Button(Labels.checkAgain) { sounds.refresh() }.buttonStyle(PanelButtonStyle()).padding(.bottom, Theme.tight * 2) }
            } else { GroupNote(Labels.lookingForSleep) }
        }
    }

    @ViewBuilder private func icon(_ maker: SoundMaker) -> some View {
        if let blocker = maker.blocker { BlockerIcon(blocker: blocker, size: 24) } else {
            Image(systemName: maker.kind == .notification ? "bell.fill" : "speaker.wave.2.fill").font(.system(size: 15)).foregroundStyle(Theme.quiet).frame(width: 24, height: 24)
        }
    }
}
