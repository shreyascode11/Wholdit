import SwiftUI
import WholditKit

struct PanelView: View {
    let model: DriveModel
    let ports: PortModel
    let files: FileModel
    let hover: HoverState
    /// For things picked with the button instead of dropped.
    var onChoose: ([URL]) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) { card }
            .font(Theme.body)
            .padding(Theme.padding)
            .padding(.top, -Theme.gap) // the window already leaves room for its close button
            .frame(width: Theme.width, alignment: .leading)
            .overlay {
                if hover.isOver {
                    RoundedRectangle(cornerRadius: Theme.panelCorner - 4).strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4])).padding(Theme.tight)
                }
            }
            .animation(Theme.quick, value: hover.isOver)
            .onChange(of: Labels.announcement(model.state)) { _, text in
                if let text { AccessibilityNotification.Announcement(text).post() }
            }
            .onChange(of: Labels.announcement(files.state)) { _, text in
                if let text { AccessibilityNotification.Announcement(text).post() }
            }
            .onChange(of: Labels.announcement(ports.state) ?? ports.typedError) { _, text in
                if let text { AccessibilityNotification.Announcement(text).post() }
            }
    }

    @ViewBuilder private var card: some View {
        switch model.state {
        case .idle:
            if !files.state.isIdle { FileCard(files: files) } else if !ports.state.isIdle { PortCard(ports: ports) } else {
                RestingCard(model: model, ports: ports, isOver: hover.isOver, onChoose: onChoose)
            }
        case .confirming(let volume, let others):
            Message(symbol: "externaldrive.fill", title: "\(Labels.ejectName(volume.name))?", text: Labels.confirm(volume, others))
            Actions { Button(Labels.cancel) { model.reset() }.keyboardShortcut(.cancelAction) } main: { Button(Labels.ejectAll) { model.eject(volume) } }
        case .inspecting(let volume):
            HStack(spacing: Theme.gap) {
                ProgressView().controlSize(.small).frame(width: Theme.icon)
                VStack(alignment: .leading, spacing: Theme.tight) {
                    Text(Labels.ejecting(volume)).font(Theme.headline)
                    Text(Labels.looking).foregroundStyle(Theme.quiet)
                }
            }
        case .blocked(let problem): BlockedCard(model: model, problem: problem)
        case .waiting(_, let blocker, let stage):
            WaitingCard(blocker: blocker, stage: stage, text: Labels.waiting(blocker, stage),
                        onShow: { model.show($0) }, onStop: { model.stopWaiting() }, onForce: { model.forceQuit(blocker, userConfirmed: true) }).id(blocker.id)
        case .done(let names):
            Message(symbol: "checkmark.circle.fill", tint: Theme.accent, title: Labels.safe, text: Labels.out(names))
            Actions { EmptyView() } main: { Button(Labels.done) { model.reset() } }
        case .failed(let why):
            Message(symbol: "exclamationmark.triangle.fill", tint: Theme.warning, title: Labels.couldNot, text: why)
            Actions { EmptyView() } main: { Button(Labels.back) { model.reset() } }
        }
    }
}

/// A headline, usually with one sentence under it.
struct Message: View {
    let symbol: String
    var tint: Color = .secondary
    let title: String
    var text: String?

    var body: some View {
        HStack(alignment: text == nil ? .center : .top, spacing: Theme.gap) {
            Image(systemName: symbol).font(.system(size: 24)).foregroundStyle(tint).frame(width: Theme.icon).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.tight) {
                Text(title).font(Theme.headline).accessibilityAddTraits(.isHeader)
                if let text { Text(text).foregroundStyle(Theme.quiet) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Secondary buttons side by side, or below each other when a long name needs the room.
struct RowButtons<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.tight * 2) { content }
            VStack(alignment: .leading, spacing: Theme.tight * 2) { content }
        }
        .buttonStyle(PanelButtonStyle())
    }
}

/// One main button per card, as wide as the card so its text is never cut short. The Return key presses it.
struct Actions<Side: View, Main: View>: View {
    @ViewBuilder let side: Side
    @ViewBuilder let main: Main

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.tight * 2) {
            main.buttonStyle(PanelButtonStyle(isMain: true, fills: true)).keyboardShortcut(.defaultAction)
            RowButtons { side }
        }
        .padding(.top, Theme.tight)
    }
}
