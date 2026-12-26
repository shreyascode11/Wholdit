import SwiftUI
import WholditKit

struct BlockedCard: View {
    let model: DriveModel
    let problem: DriveProblem

    /// With a single quittable blocker its button is the main one. Otherwise "Try again" is.
    private var onlyOne: Blocker? { problem.blockers.count == 1 && problem.blockers[0].quitTarget != nil ? problem.blockers[0] : nil }

    var body: some View {
        Message(title: Labels.headline(problem))
        if let note = problem.note { NoteLine(text: note) }

        if !problem.blockers.isEmpty { LongList(count: problem.blockers.count) { list } }
        if let remark = Sentences.completeness(problem) { Text(remark).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }

        if !problem.others.isEmpty { Text(Labels.alsoEjects(problem.others)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }

        Actions {
            Button(Labels.back) { model.reset() }
            if onlyOne != nil { Button(Labels.tryAgain) { model.retry() } }
        } main: {
            if let onlyOne { Button(Labels.quit(onlyOne, isOnlyOne: true)) { model.quit(onlyOne) } } else { Button(Labels.tryAgain) { model.retry() } }
        }
        if !problem.blockers.isEmpty { ProcessDetails(processes: problem.blockers.flatMap(\.processes)) }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            ForEach(problem.blockers) { blocker in
                HStack(alignment: .top, spacing: Theme.gap) {
                    BlockerIcon(blocker: blocker)
                    VStack(alignment: .leading, spacing: Theme.tight + 2) {
                        Text(Labels.explain(blocker).withCodeStyle).fixedSize(horizontal: false, vertical: true)
                        RowButtons {
                            if onlyOne == nil, blocker.quitTarget != nil { Button(Labels.quit(blocker, isOnlyOne: false)) { model.quit(blocker) } }
                            if blocker.kind == .app, let app = blocker.quitTarget { Button(Labels.show(blocker.displayName)) { model.show(app) } }
                            if blocker.kind == .shell, let host = blocker.host { Button(Labels.show(host.name)) { model.show(host.identity) } }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The only place that shows numbers and paths.
struct ProcessDetails: View {
    let processes: [ProcessIdentity]
    @ViewState private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.tight) {
            Button { isOpen.toggle() } label: {
                HStack(spacing: Theme.tight) {
                    Image(systemName: isOpen ? "chevron.down" : "chevron.right").frame(width: 12)
                    Text(Labels.details)
                }
            }
            .buttonStyle(QuietButtonStyle()).accessibilityLabel(Labels.details).accessibilityValue(isOpen ? Labels.shown : Labels.hidden)
            // Chrome alone can have thirty, which would be taller than the screen.
            if isOpen { if processes.count > 3 { ScrollView { list }.frame(height: 140) } else { list } }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Theme.tight) {
            ForEach(processes, id: \.self) { p in
                Text("\(String(p.pid))  \(Sentences.clean(p.executablePath))").font(Theme.mono).textSelection(.enabled).lineLimit(3).truncationMode(.middle)
            }
        }
        .foregroundStyle(Theme.quiet).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BlockerIcon: View {
    let blocker: Blocker
    var size = Theme.icon
    var body: some View {
        Group {
            if let path = blocker.bundlePath, blocker.kind == .app {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable()
            } else {
                Image(systemName: blocker.kind == .system ? "gearshape.fill" : "terminal.fill").font(.system(size: size * 0.625)).foregroundStyle(Theme.quiet)
            }
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// Shown for drives and ports while something was asked to quit.
struct WaitingCard: View {
    let blocker: Blocker
    let stage: WaitStage
    let text: String
    let onShow: (ProcessIdentity) -> Void
    let onStop: () -> Void
    let onForce: () -> Void
    @ViewState private var asksAboutForce: Bool
    /// The button appears close to where "Force quit…" was, so a double-click must not press it.
    @ViewState private var canConfirm: Bool

    init(blocker: Blocker, stage: WaitStage, text: String, asksAboutForce: Bool = false,
         onShow: @escaping (ProcessIdentity) -> Void, onStop: @escaping () -> Void, onForce: @escaping () -> Void) {
        self.blocker = blocker; self.stage = stage; self.text = text
        self.onShow = onShow; self.onStop = onStop; self.onForce = onForce
        _asksAboutForce = ViewState(initialValue: asksAboutForce)
        _canConfirm = ViewState(initialValue: asksAboutForce)
    }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.gap) {
            BlockerIcon(blocker: blocker)
            VStack(alignment: .leading, spacing: Theme.tight) {
                Text(asksAboutForce ? Labels.forceQuestion(blocker) : Labels.waitingHeadline(blocker)).font(Theme.headline).accessibilityAddTraits(.isHeader)
                if !asksAboutForce { Text(text).foregroundStyle(Theme.quiet) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !asksAboutForce { ProgressView().controlSize(.small) }
        }
        if asksAboutForce {
            // Waiting is the main button and what Return does. Force quit is never the default.
            Actions {
                Button { onForce() } label: {
                    HStack(spacing: Theme.tight + 2) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning).accessibilityHidden(true)
                        Text(Labels.forceConfirm(blocker))
                    }
                }
                .disabled(!canConfirm)
            } main: { Button(Labels.keepWaiting) { asksAboutForce = false } }
        } else {
            Actions {
                Button(Labels.stopWaiting) { onStop() }
                if stage == .canForce { Button(Labels.forceQuit, action: askAboutForce) }
            } main: {
                if stage != .asked, blocker.kind == .app, let app = blocker.quitTarget { Button(Labels.show(blocker.displayName)) { onShow(app) } }
            }
        }
    }

    private func askAboutForce() {
        canConfirm = false
        asksAboutForce = true
        Task { try? await Task.sleep(for: .milliseconds(600)); canConfirm = true }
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
