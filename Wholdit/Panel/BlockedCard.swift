import SwiftUI
import WholditKit

struct BlockedCard: View {
    let model: DriveModel
    let problem: DriveProblem
    @ViewState private var showsDetails = false

    /// With a single quittable blocker its button is the main one. Otherwise "Try again" is.
    private var onlyOne: Blocker? { problem.blockers.count == 1 && problem.blockers[0].quitTarget != nil ? problem.blockers[0] : nil }

    var body: some View {
        if let note = problem.note { Text(note).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }
        Text(Labels.headline(problem)).font(Theme.headline).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)

        if problem.blockers.count > 4 { ScrollView { list }.frame(height: 300) } else if !problem.blockers.isEmpty { list }
        if let remark = Sentences.completeness(problem) { Text(remark).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }

        Actions {
            Button(Labels.back) { model.reset() }
            if onlyOne != nil { Button(Labels.tryAgain) { model.retry() } }
        } main: {
            if let onlyOne { Button(Labels.quit(onlyOne, isOnlyOne: true)) { model.quit(onlyOne) } } else { Button(Labels.tryAgain) { model.retry() } }
        }
        if !problem.blockers.isEmpty { details }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            ForEach(problem.blockers) { blocker in
                HStack(alignment: .top, spacing: Theme.gap) {
                    BlockerIcon(blocker: blocker)
                    VStack(alignment: .leading, spacing: Theme.tight + 2) {
                        Text(Labels.explain(blocker).withCodeStyle).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: Theme.tight * 2) {
                            if onlyOne == nil, blocker.quitTarget != nil { Button(Labels.quit(blocker, isOnlyOne: false)) { model.quit(blocker) } }
                            if blocker.kind == .app, let app = blocker.quitTarget { Button(Labels.show(blocker.displayName)) { model.show(app) } }
                            if blocker.kind == .shell, let host = blocker.host { Button(Labels.show(host.name)) { model.show(host.identity) } }
                        }
                        .buttonStyle(PanelButtonStyle())
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var details: some View {
        DisclosureGroup(isExpanded: $showsDetails) {
            VStack(alignment: .leading, spacing: Theme.tight) {
                ForEach(problem.blockers.flatMap(\.processes), id: \.self) { p in
                    Text("\(String(p.pid))  \(Sentences.clean(p.executablePath))").font(Theme.mono).textSelection(.enabled).lineLimit(3).truncationMode(.middle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, Theme.tight)
        } label: { Text(Labels.details).font(Theme.detail) }
        .foregroundStyle(Theme.quiet)
    }
}

struct BlockerIcon: View {
    let blocker: Blocker
    var body: some View {
        Group {
            if let path = blocker.bundlePath, blocker.kind == .app {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable()
            } else {
                Image(systemName: blocker.kind == .system ? "gearshape.fill" : "terminal.fill").font(.system(size: 20)).foregroundStyle(Theme.quiet)
            }
        }
        .frame(width: Theme.icon, height: Theme.icon).accessibilityHidden(true)
    }
}

struct WaitingCard: View {
    let model: DriveModel
    let blocker: Blocker
    let stage: DriveState.WaitStage
    @ViewState private var asksAboutForce: Bool

    init(model: DriveModel, blocker: Blocker, stage: DriveState.WaitStage, asksAboutForce: Bool = false) {
        self.model = model; self.blocker = blocker; self.stage = stage
        _asksAboutForce = ViewState(initialValue: asksAboutForce)
    }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.gap) {
            BlockerIcon(blocker: blocker)
            VStack(alignment: .leading, spacing: Theme.tight) {
                Text(asksAboutForce ? Labels.forceQuestion(blocker) : Labels.waitingHeadline(blocker)).font(Theme.headline).accessibilityAddTraits(.isHeader)
                if !asksAboutForce { Text(Labels.waiting(blocker, stage)).foregroundStyle(Theme.quiet) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !asksAboutForce { ProgressView().controlSize(.small) }
        }
        if asksAboutForce {
            // Waiting is the main button and what Return does. Force quit is never the default.
            Actions { Button(Labels.forceConfirm(blocker)) { model.forceQuit(blocker, userConfirmed: true) } } main: { Button(Labels.keepWaiting) { asksAboutForce = false } }
        } else {
            Actions {
                Button(Labels.stopWaiting) { model.stopWaiting() }
                if stage == .canForce { Button(Labels.forceQuit) { asksAboutForce = true } }
            } main: {
                if stage != .asked, blocker.kind == .app, let app = blocker.quitTarget { Button(Labels.show(blocker.displayName)) { model.show(app) } }
            }
        }
    }
}

extension String {
    /// Shows `file names` in code style, while the file name itself can't add links or bold text.
    var withCodeStyle: AttributedString {
        var out = AttributedString()
        for (i, part) in split(separator: "`", omittingEmptySubsequences: false).enumerated() {
            var piece = AttributedString(String(part))
            if i % 2 == 1 { piece.font = .system(size: 12, design: .monospaced) }
            out += piece
        }
        return out
    }
}
