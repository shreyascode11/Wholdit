import SwiftUI
import WholditKit

/// Part of the start screen: which app came to the front by itself. Only there when one did. Nothing is closed from the list.
struct FocusSection: View {
    let focus: FocusModel
    let rowsShown: Double

    var body: some View {
        SectionGroup(title: Labels.whoJumped) {
            GroupRows(items: focus.jumps, shown: rowsShown) { jump in
                GroupRow(name: Sentences.clean(jump.blocker.displayName), detail: Labels.focusRowDetail(jump)) {
                    BlockerIcon(blocker: jump.blocker, size: 24)
                } trailing: {
                    Button(Labels.focusRowButton(jump)) { focus.open(jump) }.buttonStyle(PanelButtonStyle()).accessibilityLabel(Labels.focusRowSpoken(jump))
                }
            }
        }
    }
}

/// Everything the panel shows about one app that jumped to the front.
struct FocusCard: View {
    let focus: FocusModel

    var body: some View {
        switch focus.state {
        case .idle: EmptyView()
        case .shown(let jump, let note):
            Text(Labels.focusHeadline(jump)).font(Theme.headline).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if let note { NoteLine(text: note) }
            HStack(alignment: .top, spacing: Theme.gap) {
                BlockerIcon(blocker: jump.blocker)
                Text(Labels.focusExplain(jump)).fixedSize(horizontal: false, vertical: true)
            }
            if let app = jump.blocker.quitTarget {
                Actions {
                    Button(Labels.back) { focus.reset() }
                    if jump.blocker.kind == .app { Button(Labels.show(jump.blocker.displayName)) { focus.show(app) } }
                } main: { Button(Labels.quitJumper(jump)) { focus.quit() } }
            } else {
                Actions { EmptyView() } main: { Button(Labels.back) { focus.reset() } }
            }
            ProcessDetails(processes: jump.blocker.processes)
        case .waiting(let jump, let stage):
            WaitingCard(blocker: jump.blocker, stage: stage, text: Labels.waitingForJumper(jump.blocker, stage),
                        onShow: { focus.show($0) }, onStop: { focus.stopWaiting() }, onForce: { focus.forceQuit(userConfirmed: true) }).id(jump.id)
        case .closed(let name):
            Message(title: Labels.sleepReleasedHeadline(name), text: Labels.jumperClosed)
            Actions { EmptyView() } main: { Button(Labels.done) { focus.reset() } }
        }
    }
}
