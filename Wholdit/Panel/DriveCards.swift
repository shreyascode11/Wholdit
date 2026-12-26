import SwiftUI
import WholditKit

extension PanelView {
    var driveCard: CardInfo {
        let mood = model.state.mood
        switch model.state {
        case .idle: return startCard
        case .confirming(let volume, let others):
            return CardInfo(id: "drive-confirm", scene: SceneSpec(.drive(volume.url), mood: mood), headline: "\(Labels.ejectName(volume.name))?", line: Labels.confirm(volume, others),
                            quiet: CardAction(Labels.cancel, cancels: true) { model.reset() }, main: CardAction(Labels.confirmEject(others)) { model.eject(volume) })
        case .inspecting(let volume):
            return CardInfo(id: "drive-looking", scene: SceneSpec(.drive(volume.url), mood: mood), headline: Labels.ejecting(volume), line: Labels.looking,
                            late: CardAction(Labels.stopWaiting) { model.reset() }).brief
        case .blocked(let problem): return blocked(problem)
        case .waiting(let problem, let blocker, let stage):
            return .waiting(blocker, stage, scene: SceneSpec(.drive(problem.volume.url), [blocker], mood: mood), text: Labels.waiting(blocker, stage), panel: panel,
                            onShow: { model.show($0) }, onStop: { model.stopWaiting() }, onForce: { model.forceQuit(blocker, userConfirmed: true) })
        case .done(let names):
            return CardInfo(id: "drive-done", scene: SceneSpec(.drive(nil), mood: mood), headline: Labels.safe, line: Labels.out(names), main: CardAction(Labels.done) { model.reset(); files.checkAgain() })
        case .failed(let why):
            return CardInfo(id: "drive-failed", scene: SceneSpec(.drive(nil), mood: mood), headline: Labels.couldNot, line: why, main: CardAction(Labels.back) { model.reset() })
        }
    }

    private func blocked(_ problem: DriveProblem) -> CardInfo {
        var card = CardInfo(id: "drive-blocked", scene: SceneSpec(.drive(problem.volume.url), problem.blockers, mood: model.state.mood), headline: Labels.headline(problem), line: Labels.line(problem), note: problem.note,
                            back: { model.reset() }, processes: problem.blockers.flatMap(\.processes))
        let again = CardAction(Labels.tryAgain) { model.retry() }
        guard problem.blockers.count == 1, let only = problem.blockers.first else {
            card.main = again
            if !problem.blockers.isEmpty { card.list = AnyView(LongList(count: problem.blockers.count) { list(problem.blockers) }) }
            return card
        }
        if only.quitTarget != nil { card.main = CardAction(Labels.quit(only, isOnlyOne: true)) { model.quit(only) } } else { card.main = again }
        card.quiet = show(only) ?? (only.quitTarget != nil ? again : nil)
        if only.quitTarget != nil, show(only) != nil { card.menu = [again] }
        return card
    }

    private func show(_ blocker: Blocker) -> CardAction? {
        if blocker.kind == .app, let app = blocker.quitTarget { return CardAction(Labels.show(blocker.displayName)) { model.show(app) } }
        if blocker.kind == .shell, let host = blocker.host { return CardAction(Labels.show(host.name)) { model.show(host.identity) } }
        return nil
    }

    private func list(_ blockers: [Blocker]) -> some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            ForEach(blockers) { blocker in
                ListRow(text: Labels.explain(blocker)) { BlockerIcon(blocker: blocker) } buttons: {
                    if blocker.quitTarget != nil { Button(Labels.quit(blocker, isOnlyOne: false)) { model.quit(blocker) } }
                    if let show = show(blocker) { Button(show.title, action: show.run) }
                }
            }
        }
    }
}
