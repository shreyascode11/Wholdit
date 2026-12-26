import SwiftUI
import WholditKit

/// Everything the panel shows about one file or folder.
struct FileCard: View {
    let files: FileModel

    var body: some View {
        switch files.state {
        case .idle: EmptyView()
        case .inspecting(let url, let checked):
            HStack(alignment: .top, spacing: Theme.gap) {
                ProgressView().controlSize(.small).frame(width: Theme.icon, height: 24)
                VStack(alignment: .leading, spacing: Theme.tight) {
                    Text(Labels.checkingFile(url)).font(Theme.headline).accessibilityAddTraits(.isHeader)
                    Text(Labels.fileProgress(checked)).foregroundStyle(Theme.quiet).monospacedDigit()
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack { Button(Labels.cancel) { files.reset() }.buttonStyle(PanelButtonStyle()).keyboardShortcut(.cancelAction) }
        case .found(let problem): FoundFileCard(files: files, problem: problem)
        case .confirmingUnlock(let problem, let items):
            Message(symbol: "lock.open.fill", title: Labels.unlockQuestion(items.count), text: Labels.unlockScope(problem.url))
            Actions { Button(Labels.cancel) { files.cancelUnlock() }.keyboardShortcut(.cancelAction) } main: { Button(Labels.unlockAll(items.count)) { files.confirmUnlock() } }
        case .waiting(_, let blocker, let stage):
            WaitingCard(blocker: blocker, stage: stage, text: Labels.waitingForFile(blocker, stage),
                        onShow: { files.show($0) }, onStop: { files.stopWaiting() }, onForce: { files.forceQuit(blocker, userConfirmed: true) }).id(blocker.id)
        case .clear(let url):
            Message(symbol: "magnifyingglass", title: Labels.nothingFound, text: Labels.nothingFoundText(url))
            Actions { Button(Labels.checkAgain) { files.check([url]) } } main: { Button(Labels.done) { files.reset() } }
        case .free(let url):
            Message(symbol: "checkmark.circle.fill", tint: Theme.accent, title: Labels.fileIsFree, text: Labels.tryDeleting(url))
            Actions { EmptyView() } main: { Button(Labels.done) { files.reset() } }
        }
    }
}

private struct FoundFileCard: View {
    let files: FileModel
    let problem: FileProblem

    private var processes: [ProcessIdentity] { problem.findings.compactMap(\.blocker).flatMap(\.processes) }
    private var mainFix: Finding? { problem.mainFix.map { problem.findings[$0] } }

    var body: some View {
        if let note = problem.note { Text(note).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }
        Text(Labels.headline(problem)).font(Theme.headline).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        if problem.findings.count > 4 { ScrollView { list }.frame(height: 300) } else if !problem.findings.isEmpty { list }
        if let remark = Sentences.completeness(problem) { Text(remark).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }

        Actions {
            if !problem.isFinal { Button(Labels.back) { files.reset() } }
            if mainFix != nil || problem.isFinal { Button(Labels.checkAgain) { files.checkAgain() } }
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
        case .readOnlyVolume: "externaldrive.fill"
        case .protectedBySystem: "gearshape.fill"
        case .missing, .notAllowed, .heldBy: "questionmark.circle.fill"
        }
    }

    @ViewBuilder private func fix(_ finding: Finding) -> some View {
        switch finding.remedy {
        case .unlock(let items): Button(Labels.unlock(finding, items.count)) { files.unlock(items) }
        case .quit(let blocker): Button(Labels.quit(blocker, isOnlyOne: false)) { files.quit(blocker) }
        case .reveal(let host): Button(Labels.show(finding.blocker?.host?.name ?? "")) { files.show(host) }
        case .explainOnly: EmptyView()
        }
    }

    @ViewBuilder private func showButton(_ finding: Finding) -> some View {
        if let blocker = finding.blocker, blocker.kind == .app, let app = blocker.quitTarget { Button(Labels.show(blocker.displayName)) { files.show(app) } }
    }
}
