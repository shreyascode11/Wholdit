import SwiftUI
import WholditKit

extension PanelView {
    /// Everything that is open without a window, one click away from the start screen.
    var hiddenPage: CardInfo {
        let report = hidden.report, isReliable = report?.isReliable != false, apps = report?.apps ?? []
        return CardInfo(id: "hidden", scene: SceneSpec(.mac, mood: report == nil ? .looking : isReliable ? .idle : .sorry), headline: Labels.hidden, line: Labels.hiddenLine(report), note: Labels.hiddenEnded(report), noteWarns: false,
                        list: apps.isEmpty ? nil : AnyView(GroupSurface { LongList(count: apps.count, most: 6) { ForEach(apps, content: hiddenRow) } }),
                        main: isReliable ? nil : CardAction(Labels.checkAgain) { hidden.refresh() }, back: { panel.showsHidden = false }, menu: [CardAction(Labels.refresh) { hidden.refresh() }])
    }
    private func hiddenRow(_ app: HiddenApp) -> some View {
        RowButton(name: Sentences.clean(app.blocker.displayName), detail: Labels.hiddenRowDetail(app)) { BlockerIcon(blocker: app.blocker) } run: { hidden.open(app) }
    }

    /// Everything the panel shows about one of them.
    var hiddenCard: CardInfo {
        let mood = hidden.state.mood
        switch hidden.state {
        case .idle: return hiddenPage
        case .shown(let app, let note):
            return CardInfo(id: "hidden-shown", scene: SceneSpec(.mac, [app.blocker], mood: mood), headline: Labels.hiddenHeadline(app.blocker), line: Labels.hiddenExplain(app), note: note,
                            main: CardAction(Labels.quitHidden(app.blocker)) { hidden.quit() }, back: { hidden.reset() }, processes: app.blocker.processes)
        case .waiting(let app, let stage):
            return .waiting(app.blocker, stage, scene: SceneSpec(.mac, [app.blocker], mood: mood), text: Labels.waitingForHidden(app.blocker, stage), panel: panel,
                            onShow: { hidden.show($0) }, onStop: { hidden.stopWaiting() }, onForce: { hidden.forceQuit(userConfirmed: true) })
        case .closed(let name):
            return CardInfo(id: "hidden-closed", scene: SceneSpec(.mac, mood: mood), headline: Labels.sleepReleasedHeadline(name), line: Labels.hiddenClosed, main: CardAction(Labels.done) { hidden.reset() })
        }
    }
}
