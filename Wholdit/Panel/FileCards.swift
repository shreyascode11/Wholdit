import SwiftUI
import WholditKit

extension PanelView {
    /// Everything the panel shows about one file or folder.
    var fileCard: CardInfo {
        let mood = files.state.mood
        switch files.state {
        case .idle: return startCard
        case .inspecting(let url, let checked):
            return CardInfo(id: "file-looking", scene: .file(url, mood: mood), headline: Labels.checkingFile(url), line: Labels.fileProgress(checked), quiet: CardAction(Labels.cancel, cancels: true) { files.reset() })
        case .found(let problem): return found(problem)
        case .confirmingUnlock(let problem, let items):
            return CardInfo(id: "file-confirm", scene: .file(problem.url, problem.findings, mood: mood), headline: Labels.unlockQuestion(items.count), line: Labels.unlockScope(problem.url),
                            quiet: CardAction(Labels.cancel, cancels: true) { files.cancelUnlock() }, main: CardAction(Labels.unlockAll(items.count)) { files.confirmUnlock() })
        case .waiting(let problem, let blocker, let stage):
            return .waiting(blocker, stage, scene: SceneSpec(SceneSpec.file(problem.url, mood: mood).stuck!, [blocker], mood: mood), text: Labels.waitingForFile(blocker, stage), panel: panel,
                            onShow: { files.show($0) }, onStop: { files.stopWaiting() }, onForce: { files.forceQuit(blocker, userConfirmed: true) })
        case .clear(let url):
            let again = CardAction(Labels.checkAgain) { files.check([url]) }
            let trash = Trash.isTrash(url) ? CardAction(Labels.openTrash) { panel.stayInFront(); NSWorkspace.shared.open(url) } : nil
            return CardInfo(id: "file-clear", scene: .file(url, mood: mood), headline: Labels.nothingFoundHeadline(url), line: Labels.nothingFoundText(url),
                            quiet: trash ?? again, main: CardAction(Labels.done) { files.reset() }, menu: trash == nil ? [] : [again])
        case .free(let url):
            return CardInfo(id: "file-free", scene: .file(url, mood: mood), headline: Labels.fileIsFree, line: Labels.tryDeleting(url), main: CardAction(Labels.done) { files.reset() })
        }
    }

    private func found(_ problem: FileProblem) -> CardInfo {
        var card = CardInfo(id: "file-found", scene: .file(problem.url, problem.findings, mood: files.state.mood), headline: Labels.headline(problem), line: Labels.line(problem),
                            note: problem.note, noteWarns: problem.note != Sentences.oneAtATime, back: problem.isFinal ? nil : { files.reset() }, processes: problem.findings.compactMap(\.blocker).flatMap(\.processes))
        let again = CardAction(Labels.checkAgain) { files.checkAgain() }
        if problem.findings.count > 1 { card.list = AnyView(LongList(count: problem.findings.count) { list(problem) }) }
        if let main = problem.mainFix.map({ problem.findings[$0] }) {
            card.main = fix(main)
            card.quiet = show(main) ?? again
            if show(main) != nil { card.menu = [again] }
        } else if problem.isFinal {
            card.main = CardAction(Labels.done) { files.reset() }
            card.quiet = problem.isPermanent ? nil : again
        } else {
            card.main = again
            card.quiet = problem.findings.count == 1 ? fix(problem.findings[0]) : nil
        }
        return card
    }

    private func fix(_ finding: Finding) -> CardAction? {
        switch finding.remedy {
        case .unlock(let items): CardAction(Labels.unlock(finding, items.count)) { files.unlock(items) }
        case .quit(let blocker): CardAction(Labels.quit(blocker, isOnlyOne: false)) { files.quit(blocker) }
        case .reveal(let host): CardAction(Labels.show(finding.blocker?.host?.name ?? "")) { files.show(host) }
        case .eject(let disk): CardAction(Labels.ejectName(disk.lastPathComponent)) { model.drop([disk]) }
        case .explainOnly: nil
        }
    }
    private func show(_ finding: Finding) -> CardAction? {
        guard let blocker = finding.blocker, blocker.kind == .app, let app = blocker.quitTarget else { return nil }
        return CardAction(Labels.show(blocker.displayName)) { files.show(app) }
    }

    private func list(_ problem: FileProblem) -> some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            ForEach(Array(problem.findings.enumerated()), id: \.offset) { i, finding in
                ListRow(text: Labels.explain(finding)) {
                    if let blocker = finding.blocker { BlockerIcon(blocker: blocker) } else {
                        Image(systemName: symbol(finding.reason)).font(.system(size: 20)).foregroundStyle(Theme.quiet).frame(width: Theme.icon, height: Theme.icon).accessibilityHidden(true)
                    }
                } buttons: {
                    if i != problem.mainFix {
                        if let fix = fix(finding) { Button(fix.title, action: fix.run) }
                        if let show = show(finding) { Button(show.title, action: show.run) }
                    }
                }
            }
        }
    }
    private func symbol(_ reason: Reason) -> String {
        switch reason {
        case .locked, .lockedByOther, .folderLocked: "lock.fill"
        case .noPermission, .noPermissionInside, .ownedByOther, .accessRule: "hand.raised.fill"
        case .readOnlyVolume, .openAsDisk: "externaldrive.fill"
        case .protectedBySystem: "gearshape.fill"
        case .missing, .notAllowed, .heldBy: "questionmark.circle.fill"
        }
    }
}
