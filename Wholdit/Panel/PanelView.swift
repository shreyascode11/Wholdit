import SwiftUI
import WholditKit

struct PanelView: View {
    @ObservedObject var model: DriveModel
    @ObservedObject var ports: PortModel
    @ObservedObject var files: FileModel
    @ObservedObject var sleep: SleepModel
    @ObservedObject var sounds: SoundModel
    @ObservedObject var focus: FocusModel
    @ObservedObject var panel: PanelState
    @ObservedObject var preferences: Preferences
    @ObservedObject var update: UpdateModel
    @ObservedObject var format = FormatModel()
    @ObservedObject var hidden = HiddenModel()
    @ObservedObject var sensors = SensorModel()
    @ObservedObject var shortcuts = ShortcutModel()
    @ObservedObject var net = NetModel()
    @ObservedObject var heat = HeatModel()
    @ObservedObject var memory = MemoryModel()
    /// For things picked with the button instead of dropped.
    var onChoose: ([URL]) -> Void = { _ in }
    var onNormalSize: () -> Void = {}
    var onTour: () -> Void = {}
    var onClose: () -> Void = {}
    /// In the real window the card scrolls when the window is too low for it. The scene stays in place.
    var scrolls = false

    @ViewState private var width = Theme.width

    private var nothingIsOpen: Bool { model.state.isIdle && files.state.isIdle && ports.state.isIdle && sleep.state.isIdle && sounds.state.isIdle && focus.state.isIdle && hidden.state.isIdle && sensors.state.isIdle && shortcuts.state.isIdle && net.state.isIdle && heat.state.isIdle && memory.state.isIdle && !showsFormat }
    private var showsFormat: Bool { format.isOpen && !format.state.isIdle }
    /// It has a height of its own, and nobody misses it when a drag that opened it ends somewhere else.
    var isStartScreen: Bool { !panel.showsSettings && nothingIsOpen && !panel.showsPorts && !panel.showsHidden && !panel.showsSensors && !panel.showsProblems }

    var isBrief: Bool { card.isBrief }

    /// What is on screen now. A drive wins, because it is what the user wants to unplug.
    private var card: CardInfo {
        if panel.showsSettings { return settingsCard }
        if !model.state.isIdle { return driveCard }
        if showsFormat { return formatCard }
        if !files.state.isIdle { return fileCard }
        if !sleep.state.isIdle { return sleepCard }
        if !sounds.state.isIdle { return soundCard }
        if !focus.state.isIdle { return focusCard }
        if !hidden.state.isIdle { return hiddenCard }
        if !sensors.state.isIdle { return sensorCard }
        if !shortcuts.state.isIdle { return shortcutCard }
        if !net.state.isIdle { return netCard }
        if !heat.state.isIdle { return heatCard }
        if !memory.state.isIdle { return memoryCard }
        if !ports.state.isIdle { return portCard }
        return panel.showsPorts ? portsPage : panel.showsHidden ? hiddenPage : panel.showsSensors ? sensorPage : panel.showsProblems ? problemsPage : startCard
    }

    var body: some View {
        let card = card, mood = panel.isOver ? .eager : card.scene.mood
        VStack(spacing: 0) {
            TopBar(card: card, onClose: onClose) { panel.showsSettings = true }
            SceneView(spec: card.scene, mood: mood, panel: panel, scale: min(panel.sceneHeight / Theme.scene.height, width / Theme.sceneNeeds))
                .frame(maxWidth: .infinity).frame(height: panel.sceneHeight)
            if scrolls { ScrollView { content(card) }.scrollsQuietly(showsBar: panel.needsScrolling) } else { content(card) }
        }
        .font(Theme.body)
        .frame(minWidth: scrolls ? 0 : Theme.width, maxWidth: scrolls ? .infinity : Theme.width)
        .environment(\.panelState, panel)
        .onGeometry({ $0.size.width }) { width = $0 }
        .onPointer { panel.look(at: $0, width: width) }
        .background { if scrolls { RoundedRectangle(cornerRadius: Theme.panelCorner).fill(Theme.frost).allowsHitTesting(false) } }
        .overlay {
            if panel.isOver {
                RoundedRectangle(cornerRadius: Theme.panelCorner - Theme.tight).fill(Theme.accent.opacity(0.1))
                    .overlay { RoundedRectangle(cornerRadius: Theme.panelCorner - Theme.tight).strokeBorder(Theme.accent, lineWidth: 2) }
                    .padding(Theme.tight).allowsHitTesting(false)
            }
        }
        .animation(Theme.quick, value: panel.isOver)
        .onNew(card.id) { new in panel.cardChanged(to: new, isBrief: card.isBrief) }
        .onNew(mood) { new in panel.onResult?(); if new == .popped { preferences.pop() } }
        .announces(card.id == CardInfo.forceID ? "\(card.headline) \(card.line ?? "")" : nil)
        .announces(Labels.announcement(model.state))
        .announces(Labels.announcement(format.state))
        .announces(Labels.announcement(files.state))
        .announces(Labels.announcement(sleep.state))
        .announces(Labels.announcement(sounds.state))
        .announces(Labels.announcement(focus.state))
        .announces(Labels.announcement(hidden.state))
        .announces(Labels.announcement(sensors.state))
        .announces(Labels.announcement(shortcuts.state))
        .announces(Labels.announcement(net.state))
        .announces(Labels.announcement(heat.state))
        .announces(Labels.announcement(memory.state))
        .announces(Labels.announcement(ports.state) ?? ports.typedError)
        .announces(Labels.announcement(update))
    }

    private func content(_ card: CardInfo) -> some View {
        ZStack(alignment: .top) {
            CardView(card: card)
                .fixedSize(horizontal: false, vertical: true) // or rows get squeezed
                .padding(.top, Theme.gap).padding([.horizontal, .bottom], Theme.padding)
                .onGeometry({ $0.size.height }) { panel.contentChanged($0, of: card.id) }
                .id(card.id).transition(CardFade.transition)
        }
        .animation(SceneView.standsStill ? nil : Theme.fade, value: card.id)
    }
}

/// The new card can be used at once. The old one can't any more while it fades, not even with the Return key.
private struct CardFade: ViewModifier {
    let isGone: Bool
    func body(content: Content) -> some View { content.opacity(isGone ? 0 : 1).allowsHitTesting(!isGone).disabled(isGone).accessibilityHidden(isGone) }
    static var transition: AnyTransition { .asymmetric(insertion: .opacity, removal: .modifier(active: CardFade(isGone: true), identity: CardFade(isGone: false))) }
}

private extension View {
    /// VoiceOver reads it when it changes.
    func announces(_ text: String?) -> some View {
        onNew(text) { text in if let text { announce(text) } }
    }
}
