import SwiftUI
import WholditKit

extension PanelView {
    var startCard: CardInfo {
        CardInfo(id: "start", scene: SceneSpec(), headline: Labels.whatsStuck, line: panel.isOver ? Labels.dropNow : Labels.dropHint, link: panel.isOver ? nil : CardAction(Labels.chooseLink, choose),
                 list: hasRows ? AnyView(GroupSurface { startRows }) : nil,
                 menu: [CardAction(Labels.chooseFile, choose), CardAction(Labels.checkTrash) { files.checkTrash() }, CardAction(Labels.checkPort) { panel.showsPorts = true }, CardAction(Labels.checkHidden) { hidden.refresh(); panel.showsHidden = true }, CardAction(Labels.checkSensors) { sensors.refresh(); panel.showsSensors = true }, CardAction(Labels.checkShortcuts, checkShortcuts), CardAction(Labels.checkNet) { net.check() }])
    }

    private func choose() {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.resolvesAliases = false // or a shortcut would be swapped for its original
        picker.message = Labels.chooseHint
        picker.prompt = Labels.choose
        picker.level = .modalPanel // above our own floating panel
        comeToFront()
        if picker.runModal() == .OK { onChoose(picker.urls) }
    }

    // MARK: What is happening now

    private var isLooking: Bool { sleep.report == nil || sounds.report == nil }
    private var awake: [SleepHolder] { sleep.report?.mine ?? [] }
    /// Playing now first. Older ones are only interesting for a moment.
    private var heard: [SoundMaker] { Array((sounds.report?.makers ?? []).prefix(3)) }
    private var portsInUse: PortList? { ports.list.flatMap { $0.isReliable && $0.mine.isEmpty ? nil : $0 } }
    private var hasRows: Bool {
        !model.drives.isEmpty || shortcuts.stuck != nil || update.available != nil || format.hasJob || !focus.jumps.isEmpty || !awake.isEmpty || sensors.report?.on.isEmpty == false || !heard.isEmpty || portsInUse != nil || isLooking || hidden.report.map { !$0.isReliable || !$0.apps.isEmpty || !$0.ended.isEmpty } == true
            || sleep.report.map { !$0.isReliable || Labels.sleepNote($0) != nil } == true || sounds.report?.isReliable == false
    }

    /// Only drives have a button. Everything else opens a card, and nothing is closed from here.
    @ViewBuilder private var startRows: some View {
        ForEach(model.drives) { drive in
            let shared = model.companions[drive.id].flatMap { $0.isEmpty ? nil : Labels.alsoEjects($0) }
            DriveRow(name: Sentences.clean(drive.name), detail: shared ?? Labels.formatRow(drive), canOpen: drive.fit != nil, isBusy: format.state.isBusy && format.isUsing(drive)) {
                Image(nsImage: SceneIcons.volume(drive.url)).resizable().frame(width: Theme.rowIcon, height: Theme.rowIcon)
            } onOpen: { format.open(drive) } onEject: { model.eject(drive) }
        }
        if format.hasJob, let name = Labels.formatJobName(format.state), let detail = Labels.formatJob(format.state) {
            RowButton(name: name, detail: detail) { SymbolTile(symbol: "arrow.triangle.2.circlepath", tint: .accent) } run: { format.open() }
        }
        shortcutRow
        ForEach(focus.jumps) { jump in
            RowButton(name: Sentences.clean(jump.blocker.displayName), detail: Labels.focusRowDetail(jump)) { BlockerIcon(blocker: jump.blocker, size: Theme.rowIcon) } run: { focus.open(jump) }
        }
        // Only what is on. What was on a moment ago is on the page in the menu.
        ForEach(sensors.report?.on ?? [], content: sensorRow)
        ForEach(awake) { holder in
            RowButton(name: Sentences.clean(holder.blocker.displayName), detail: Labels.sleepRowDetail(holder)) { BlockerIcon(blocker: holder.blocker, size: Theme.rowIcon) } run: { sleep.open(holder) }
        }
        if let report = sleep.report {
            if !report.isReliable { failed(Labels.sleepFailed) { sleep.refresh() } } else if let note = Labels.sleepNote(report) { GroupNote(note) }
        }
        ForEach(heard) { maker in
            if let run = open(maker) {
                RowButton(name: Labels.soundName(maker), detail: Labels.soundDetail(maker), hint: Labels.soundHint(maker)) { icon(maker) } run: { run() }
            } else { GroupRow(name: Labels.soundName(maker), detail: Labels.soundDetail(maker)) { icon(maker) } trailing: { EmptyView() } }
        }
        if sounds.report?.isReliable == false { failed(Labels.soundFailed) { sounds.refresh() } }
        if let report = hidden.report {
            if !report.isReliable { failed(Labels.hiddenFailed) { hidden.refresh() } }
            if !report.apps.isEmpty {
                RowButton(name: Labels.hidden, detail: Labels.hiddenSummary(report.apps)) { SymbolTile(symbol: "eye.slash.fill", tint: .dark) } run: { panel.showsHidden = true }
            }
            if !report.ended.isEmpty {
                RowButton(name: Labels.endedSummary(report.ended), detail: Labels.endedNames(report.ended)) { SymbolTile(symbol: "dock.rectangle", tint: .dark) } run: { panel.showsHidden = true }
            }
        }
        if let list = portsInUse {
            RowButton(name: Labels.ports, detail: Labels.portsSummary(list)) { SymbolTile(symbol: "network", tint: .accent) } run: { panel.showsPorts = true }
        }
        if isLooking { GroupNote(Labels.lookingForSleep) }
        // Last, so that it never moves something that is about to be clicked.
        if let newest = update.available {
            GroupRow(name: Labels.updateIsOut(newest), detail: Labels.updateYouHave(update.current)) { SymbolTile(symbol: "arrow.down", tint: .accent) } trailing: { UpdateButton() }
        }
    }

    /// "Couldn't check" must never look like "nothing". A click checks again.
    private func failed(_ text: String, again: @escaping () -> Void) -> some View {
        RowButton(name: text, detail: Labels.clickToCheck, nameLines: 2, trailing: "arrow.clockwise") { SymbolTile(symbol: "questionmark") } run: { again() }
    }
    private func open(_ maker: SoundMaker) -> (() -> Void)? {
        if maker.browser != nil { return { sounds.open(maker) } }
        if maker.notificationApp != nil { return { sounds.openNotificationSettings(maker) } }
        return maker.showTarget != nil ? { sounds.show(maker) } : nil
    }
    @ViewBuilder private func icon(_ maker: SoundMaker) -> some View {
        if let blocker = maker.blocker { BlockerIcon(blocker: blocker, size: Theme.rowIcon) } else { SymbolTile(symbol: maker.kind == .notification ? "bell.fill" : "speaker.wave.2.fill", tint: .warm) }
    }
}
