import SwiftUI
import WholditKit

/// Part of the start screen: who keeps this Mac awake.
struct SleepSection: View {
    let sleep: SleepModel
    let rowsShown: Double

    var body: some View {
        SectionGroup(title: Labels.keepsAwake) {
            if let report = sleep.report {
                GroupRows(items: report.mine, shown: rowsShown) { holder in
                    GroupRow(name: Sentences.clean(holder.blocker.displayName), detail: Labels.sleepRowDetail(holder)) {
                        BlockerIcon(blocker: holder.blocker, size: 24)
                    } trailing: {
                        // Opens the card. Nothing is closed from the list.
                        Button(Labels.sleepRowButton(holder)) { sleep.open(holder) }
                            .buttonStyle(PanelButtonStyle()).accessibilityLabel(Labels.sleepRowSpoken(holder))
                    }
                }
                if let remark = Labels.sleepRemark(report) { GroupNote(remark) }
                if !report.isReliable { Button(Labels.checkAgain) { sleep.refresh() }.buttonStyle(PanelButtonStyle()).padding(.bottom, Theme.tight * 2) }
            } else {
                GroupNote(Labels.lookingForSleep)
            }
        }
    }
}

extension PanelView {
    /// Everything the panel shows about one app that keeps the Mac awake.
    var sleepCard: CardInfo {
        let mood = sleep.state.mood
        switch sleep.state {
        case .idle: return startCard
        case .held(let holder, let note):
            var card = CardInfo(id: "sleep-held", scene: SceneSpec(.mac, [holder.blocker], mood: mood), headline: Labels.sleepHeadline(holder), line: Labels.sleepExplain(holder), note: note,
                                back: { sleep.reset() }, processes: holder.blocker.processes)
            if let target = holder.blocker.quitTarget {
                card.main = CardAction(Labels.sleepQuit(holder)) { sleep.quit() }
                if holder.blocker.kind == .app { card.quiet = CardAction(Labels.show(holder.blocker.displayName)) { sleep.show(target) } }
            } else { card.main = CardAction(Labels.done) { sleep.reset() } }
            return card
        case .waiting(let holder, let stage):
            return .waiting(holder.blocker, stage, scene: SceneSpec(.mac, [holder.blocker], mood: mood), text: Labels.waitingForSleep(holder.blocker, stage), panel: panel,
                            onShow: { sleep.show($0) }, onStop: { sleep.stopWaiting() }, onForce: { sleep.forceQuit(userConfirmed: true) })
        case .checking(let holder):
            return CardInfo(id: "sleep-checking", scene: SceneSpec(.mac, [holder.blocker], mood: mood), headline: Labels.checkingSleep, line: "\(Labels.sleepReleasedHeadline(holder.blocker.displayName)).")
        case .released(let name, let left):
            return CardInfo(id: "sleep-released", scene: SceneSpec(.mac, mood: mood), headline: Labels.sleepReleasedHeadline(name), line: Labels.sleepReleased(left), main: CardAction(Labels.done) { sleep.reset() })
        }
    }
}
