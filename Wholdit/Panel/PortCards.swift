import SwiftUI
import WholditKit

/// Everything the panel shows about one port.
struct PortCard: View {
    let ports: PortModel

    var body: some View {
        switch ports.state {
        case .idle: EmptyView()
        case .checking(let port):
            HStack(spacing: Theme.gap) {
                ProgressView().controlSize(.small).frame(width: Theme.icon)
                Text(Labels.checking(port)).font(Theme.headline)
            }
            .frame(minHeight: Theme.row)
        case .held(let report): HeldPortCard(ports: ports, report: report)
        case .waiting(_, let holder, let stage):
            WaitingCard(blocker: holder.blocker, stage: stage, text: Labels.waiting(holder, stage),
                        onShow: { ports.show($0) }, onStop: { ports.stopWaiting() }, onForce: { ports.forceQuit(holder, userConfirmed: true) }).id(holder.id)
        case .free(let port):
            Message(symbol: "checkmark.circle.fill", tint: Theme.accent, title: Sentences.free(port))
            Actions { EmptyView() } main: { Button(Labels.done) { ports.reset() } }
        case .clearing(let port):
            Message(symbol: "clock.fill", title: Labels.notSureYet, text: Sentences.clearing(port))
            Actions { Button(Labels.back) { ports.reset() } } main: { Button(Labels.checkAgain) { ports.check(port) } }
        }
    }
}

private struct HeldPortCard: View {
    let ports: PortModel
    let report: PortReport
    @ViewState private var hasCopied = false

    /// With a single holder, its fix is the main button. Otherwise "Check again" is.
    private var onlyOne: PortHolder? { report.holders.count == 1 && hasFix(report.holders[0]) ? report.holders[0] : nil }

    var body: some View {
        if let note = report.note { Text(note).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }
        Text(Labels.portHeadline(report)).font(Theme.headline).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        if report.holders.count > 3 { ScrollView { list }.frame(height: 300) } else if !report.holders.isEmpty { list }
        if let remark = Sentences.completeness(report) { Text(remark).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }

        Actions {
            Button(Labels.back) { ports.reset() }
            if let onlyOne {
                Button(Labels.checkAgain) { ports.check(report.port) }
                showButton(onlyOne)
            }
        } main: {
            if let onlyOne { fix(onlyOne) } else { Button(Labels.checkAgain) { ports.check(report.port) } }
        }
        if !report.holders.isEmpty { ProcessDetails(processes: report.holders.flatMap(\.blocker.processes)) }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            ForEach(report.holders) { holder in
                HStack(alignment: .top, spacing: Theme.gap) {
                    BlockerIcon(blocker: holder.blocker)
                    VStack(alignment: .leading, spacing: Theme.tight + 2) {
                        Text(Sentences.describe(holder, port: report.port).withCodeStyle)
                        if let more = Labels.explain(holder) { Text(more).foregroundStyle(Theme.quiet) }
                        if let command = Labels.command(holder.advice) {
                            Text(command).font(Theme.mono).textSelection(.enabled).padding(Theme.tight * 2)
                                .frame(maxWidth: .infinity, alignment: .leading).background(Theme.subtle, in: .rect(cornerRadius: Theme.corner))
                        }
                        if onlyOne == nil {
                            HStack(spacing: Theme.tight * 2) { fix(holder); showButton(holder) }.buttonStyle(PanelButtonStyle())
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func hasFix(_ holder: PortHolder) -> Bool {
        switch holder.advice {
        case .quit, .airPlay, .brewService: true
        case .container, .otherUser, .system, .closeYourself: false
        }
    }

    @ViewBuilder private func fix(_ holder: PortHolder) -> some View {
        switch holder.advice {
        case .quit: Button(Labels.free(holder, port: report.port, isOnlyOne: onlyOne != nil)) { ports.quit(holder) }
        case .airPlay: Button(Labels.openSettings) { NSWorkspace.shared.open(Labels.airPlaySettings) }
        case .brewService:
            Button(hasCopied ? Labels.copied : Labels.copyCommand) {
                guard let command = Labels.command(holder.advice) else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
                hasCopied = true
                AccessibilityNotification.Announcement(Labels.copied).post()
                Task { try? await Task.sleep(for: .seconds(2)); hasCopied = false }
            }
        case .container, .otherUser, .system, .closeYourself: EmptyView()
        }
    }

    @ViewBuilder private func showButton(_ holder: PortHolder) -> some View {
        if holder.blocker.kind == .app, let app = holder.blocker.quitTarget {
            Button(Labels.show(holder.blocker.displayName)) { ports.show(app) }
        }
    }
}
