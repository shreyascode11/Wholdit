import SwiftUI
import WholditKit

struct PanelView: View {
    let model: DriveModel
    let ports: PortModel
    let files: FileModel
    let sleep: SleepModel
    let sounds: SoundModel
    let focus: FocusModel
    let panel: PanelState
    let preferences: Preferences
    /// For things picked with the button instead of dropped.
    var onChoose: ([URL]) -> Void = { _ in }
    var onNormalSize: () -> Void = {}
    /// In the real window the card scrolls when the window is too low for it. Plunk stays in place.
    var scrolls = false

    @ViewState private var width = Theme.width

    private var mood: Mood {
        if panel.isOver { return .eager }
        if panel.showsSettings || showsWelcome { return .idle }
        return !model.state.isIdle ? model.state.mood : !files.state.isIdle ? files.state.mood : !sleep.state.isIdle ? sleep.state.mood : !sounds.state.isIdle ? sounds.state.mood : !focus.state.isIdle ? focus.state.mood : ports.mood
    }
    private var nothingIsOpen: Bool { model.state.isIdle && files.state.isIdle && ports.state.isIdle && sleep.state.isIdle && sounds.state.isIdle && focus.state.isIdle }
    private var showsWelcome: Bool { !preferences.hasSeenWelcome && nothingIsOpen }

    /// The start screen has a drop area that lights up. Everywhere else the whole window does.
    var showsDropArea: Bool { !panel.showsSettings && !showsWelcome && nothingIsOpen }

    var body: some View {
        VStack(spacing: Theme.gap) {
            PlunkView(mood: mood, panel: panel)
            if scrolls { ScrollView { content }.scrollBounceBehavior(.basedOnSize) } else { content }
        }
            .font(Theme.body)
            .padding(.top, Theme.padding - Theme.gap * 2) // the window already leaves room for its close button
            .frame(minWidth: scrolls ? 0 : Theme.width, maxWidth: scrolls ? .infinity : Theme.width)
            .environment(panel)
            .onChange(of: showsDropArea) { panel.cardChanged() }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onContinuousHover { phase in
                if case .active(let point) = phase { panel.look(at: point, width: width) } else { panel.look(at: nil, width: width) }
            }
            .overlay {
                if panel.isOver, !showsDropArea {
                    RoundedRectangle(cornerRadius: Theme.panelCorner - 4).strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4])).padding(Theme.tight)
                        .ignoresSafeArea() // around the whole window, not through Plunk
                }
            }
            .animation(Theme.quick, value: panel.isOver)
            .onChange(of: mood) { _, new in panel.cardChanged(); panel.onResult?(); if new == .popped { preferences.pop() } }
            .onChange(of: Labels.announcement(model.state)) { _, text in
                if let text { AccessibilityNotification.Announcement(text).post() }
            }
            .onChange(of: Labels.announcement(files.state)) { _, text in
                if let text { AccessibilityNotification.Announcement(text).post() }
            }
            .onChange(of: Labels.announcement(sleep.state)) { _, text in
                if let text { AccessibilityNotification.Announcement(text).post() }
            }
            .onChange(of: Labels.announcement(sounds.state)) { _, text in
                if let text { AccessibilityNotification.Announcement(text).post() }
            }
            .onChange(of: Labels.announcement(focus.state)) { _, text in
                if let text { AccessibilityNotification.Announcement(text).post() }
            }
            .onChange(of: Labels.announcement(ports.state) ?? ports.typedError) { _, text in
                if let text { AccessibilityNotification.Announcement(text).post() }
            }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Theme.gap) { card }
            .fixedSize(horizontal: false, vertical: true) // or rows get squeezed
            .padding([.horizontal, .bottom], Theme.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panel.contentChanged($0) }
    }

    @ViewBuilder private var card: some View {
        if panel.showsSettings {
            SettingsCard(preferences: preferences, onNormalSize: onNormalSize) { panel.showsSettings = false }
        } else if showsWelcome {
            WelcomeCard(preferences: preferences) {
                guard let file = Practice.make() else { return false }
                preferences.hasSeenWelcome = true
                files.check([file])
                return true
            } onSkip: { preferences.hasSeenWelcome = true }
        } else { stateCard }
    }

    @ViewBuilder private var stateCard: some View {
        switch model.state {
        case .idle:
            if !files.state.isIdle { FileCard(files: files) { model.drop([$0]) } } else if !sleep.state.isIdle { SleepCard(sleep: sleep) } else if !sounds.state.isIdle { SoundCard(sounds: sounds) } else if !focus.state.isIdle { FocusCard(focus: focus) } else if !ports.state.isIdle { PortCard(ports: ports) } else {
                RestingCard(model: model, ports: ports, sleep: sleep, sounds: sounds, focus: focus, preferences: preferences, isOver: panel.isOver, rowsShown: panel.rowsShown(portsOpen: preferences.showsPorts, jumps: focus.jumps.count), onChoose: onChoose, onTrash: { files.checkTrash() }) {
                    preferences.refreshLoginItem()
                    panel.showsSettings = true
                }
            }
        case .confirming(let volume, let others):
            Message(title: "\(Labels.ejectName(volume.name))?", text: Labels.confirm(volume, others))
            Actions { Button(Labels.cancel) { model.reset() }.keyboardShortcut(.cancelAction) } main: { Button(Labels.confirmEject(others)) { model.eject(volume) } }
        case .inspecting(let volume):
            Message(title: Labels.ejecting(volume), text: Labels.looking, isBusy: true)
            StopWhenSlow { model.reset() }
        case .blocked(let problem): BlockedCard(model: model, problem: problem)
        case .waiting(_, let blocker, let stage):
            WaitingCard(blocker: blocker, stage: stage, text: Labels.waiting(blocker, stage),
                        onShow: { model.show($0) }, onStop: { model.stopWaiting() }, onForce: { model.forceQuit(blocker, userConfirmed: true) }).id(blocker.id)
        case .done(let names):
            Message(title: Labels.safe, text: Labels.out(names))
            Actions { EmptyView() } main: { Button(Labels.done) { model.reset(); files.checkAgain() } }
        case .failed(let why):
            Message(title: Labels.couldNot, text: why)
            Actions { EmptyView() } main: { Button(Labels.back) { model.reset() } }
        }
    }
}

/// A headline under Plunk, usually with one sentence.
struct Message: View {
    let title: String
    var text: String?
    var isBusy = false

    var body: some View {
        VStack(spacing: Theme.tight) {
            Text(title).font(Theme.headline).accessibilityAddTraits(.isHeader)
            if let text { Text(text).foregroundStyle(Theme.quiet).monospacedDigit() }
            if isBusy { ProgressView().controlSize(.small).padding(.top, Theme.tight).accessibilityHidden(true) }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }
}

/// A way out for the rare time when macOS needs very long. It stays hidden at first, because most ejects take half a second.
struct StopWhenSlow: View {
    let onStop: () -> Void
    @ViewState private var isSlow = false

    var body: some View {
        Group { if isSlow { Button(Labels.stopWaiting, action: onStop).buttonStyle(PanelButtonStyle(fills: true)).keyboardShortcut(.cancelAction) } }
            .task { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { isSlow = true } }
    }
}

/// News about the last step, under the headline.
struct NoteLine: View {
    let text: String
    var isWarning = true

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.tight * 2) {
            if isWarning { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning).accessibilityHidden(true) }
            Text(text).foregroundStyle(isWarning ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.quiet)).fixedSize(horizontal: false, vertical: true)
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
