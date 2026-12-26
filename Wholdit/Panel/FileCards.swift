import SwiftUI
import WholditKit

/// Everything the panel shows about one file or folder.
struct FileCard: View {
    let files: FileModel
    let onEject: (URL) -> Void
    @Environment(PanelState.self) private var panel: PanelState?

    var body: some View {
        switch files.state {
        case .idle: EmptyView()
        case .inspecting(let url, let checked):
            Message(title: Labels.checkingFile(url), text: Labels.fileProgress(checked), isBusy: true)
            Button(Labels.cancel) { files.reset() }.buttonStyle(PanelButtonStyle(fills: true)).keyboardShortcut(.cancelAction)
        case .found(let problem): FoundFileCard(files: files, problem: problem, onEject: onEject)
        case .confirmingUnlock(let problem, let items):
            Message(title: Labels.unlockQuestion(items.count), text: Labels.unlockScope(problem.url))
            Actions { Button(Labels.cancel) { files.cancelUnlock() }.keyboardShortcut(.cancelAction) } main: { Button(Labels.unlockAll(items.count)) { files.confirmUnlock() } }
        case .waiting(_, let blocker, let stage):
            WaitingCard(blocker: blocker, stage: stage, text: Labels.waitingForFile(blocker, stage),
                        onShow: { files.show($0) }, onStop: { files.stopWaiting() }, onForce: { files.forceQuit(blocker, userConfirmed: true) }).id(blocker.id)
        case .clear(let url):
            Message(title: Labels.nothingFoundHeadline(url), text: Labels.nothingFoundText(url))
            Actions {
                Button(Labels.checkAgain) { files.check([url]) }
                if Trash.isTrash(url) { Button(Labels.openTrash) { panel?.stayInFront(); NSWorkspace.shared.open(url) } }
            } main: { Button(Labels.done) { files.reset() } }
        case .free(let url):
            Message(title: Labels.fileIsFree, text: Labels.tryDeleting(url))
            Actions { EmptyView() } main: { Button(Labels.done) { files.reset() } }
        }
    }
}

private struct FoundFileCard: View {
    let files: FileModel
    let problem: FileProblem
    let onEject: (URL) -> Void

    private var processes: [ProcessIdentity] { problem.findings.compactMap(\.blocker).flatMap(\.processes) }
    private var mainFix: Finding? { problem.mainFix.map { problem.findings[$0] } }

    var body: some View {
        Message(title: Labels.headline(problem))
        if let note = problem.note { NoteLine(text: note, isWarning: note != Sentences.oneAtATime) }
        if !problem.findings.isEmpty { LongList(count: problem.findings.count) { list } }
        if let remark = Sentences.completeness(problem) { Text(remark).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }

        Actions {
            if !problem.isFinal { Button(Labels.back) { files.reset() } }
            if mainFix != nil || problem.isFinal && !problem.isPermanent { Button(Labels.checkAgain) { files.checkAgain() } }
            if let mainFix { showButton(mainFix) }
        } main: {
            if let mainFix { fix(mainFix) } else if problem.isFinal { Button(Labels.done) { files.reset() } } else { Button(Labels.checkAgain) { files.checkAgain() } }
        }
        if !processes.isEmpty { ProcessDetails(processes: processes) }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            ForEach(Array(problem.findings.enumerated()), id: \.offset) { i, finding in
                HStack(alignment: .top, spacing: Theme.gap) {
                    if let blocker = finding.blocker { BlockerIcon(blocker: blocker) } else {
                        Image(systemName: symbol(finding.reason)).font(.system(size: 20)).foregroundStyle(Theme.quiet).frame(width: Theme.icon, height: Theme.icon).accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: Theme.tight + 2) {
                        Text(Labels.explain(finding).withCodeStyle).frame(minHeight: Theme.icon, alignment: .leading)
                        if i != problem.mainFix { RowButtons { fix(finding); showButton(finding) } }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

    @ViewBuilder private func fix(_ finding: Finding) -> some View {
        switch finding.remedy {
        case .unlock(let items): Button(Labels.unlock(finding, items.count)) { files.unlock(items) }
        case .quit(let blocker): Button(Labels.quit(blocker, isOnlyOne: false)) { files.quit(blocker) }
        case .reveal(let host): Button(Labels.show(finding.blocker?.host?.name ?? "")) { files.show(host) }
        case .eject(let disk): Button(Labels.ejectName(disk.lastPathComponent)) { onEject(disk) }
        case .explainOnly: EmptyView()
        }
    }

    @ViewBuilder private func showButton(_ finding: Finding) -> some View {
        if let blocker = finding.blocker, blocker.kind == .app, let app = blocker.quitTarget { Button(Labels.show(blocker.displayName)) { files.show(app) } }
    }
}
