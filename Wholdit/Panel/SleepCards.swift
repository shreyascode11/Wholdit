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

/// Everything the panel shows about one app that keeps the Mac awake.
struct SleepCard: View {
    let sleep: SleepModel

    var body: some View {
        switch sleep.state {
        case .idle: EmptyView()
        case .held(let holder, let note):
            Text(Labels.sleepHeadline(holder)).font(Theme.headline).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if let note { NoteLine(text: note) }
            HStack(alignment: .top, spacing: Theme.gap) {
                BlockerIcon(blocker: holder.blocker)
                Text(Labels.sleepExplain(holder)).fixedSize(horizontal: false, vertical: true)
            }
            if holder.blocker.quitTarget != nil {
                Actions {
                    Button(Labels.back) { sleep.reset() }
                    if holder.blocker.kind == .app, let app = holder.blocker.quitTarget { Button(Labels.show(holder.blocker.displayName)) { sleep.show(app) } }
                } main: { Button(Labels.sleepQuit(holder)) { sleep.quit() } }
            } else {
                Actions { EmptyView() } main: { Button(Labels.back) { sleep.reset() } }
            }
            ProcessDetails(processes: holder.blocker.processes)
        case .waiting(let holder, let stage):
            WaitingCard(blocker: holder.blocker, stage: stage, text: Labels.waitingForSleep(holder.blocker, stage),
                        onShow: { sleep.show($0) }, onStop: { sleep.stopWaiting() }, onForce: { sleep.forceQuit(userConfirmed: true) }).id(holder.id)
        case .checking: Message(title: Labels.checkingSleep, isBusy: true)
        case .released(let name, let left):
            Message(title: Labels.sleepReleasedHeadline(name), text: Labels.sleepReleased(left))
            Actions { EmptyView() } main: { Button(Labels.done) { sleep.reset() } }
        }
    }
}
