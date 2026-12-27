import SwiftUI
import WholditKit

extension PanelView {
    /// Who uses the camera, the microphone and the screen, one click away from the start screen.
    var sensorPage: CardInfo {
        let report = sensors.report, uses = report?.uses ?? [], isReliable = report?.isReliable != false
        return CardInfo(id: "sensors", scene: SceneSpec(.sensor(uses.first { $0.isOn }?.sensors.first), mood: report == nil ? .looking : isReliable || !uses.isEmpty ? .idle : .sorry), headline: Labels.sensorsHeadline, line: Labels.sensorsLine(report),
                        list: uses.isEmpty ? nil : AnyView(GroupSurface { LongList(count: uses.count, most: 6) { ForEach(uses, content: sensorRow) } }),
                        main: isReliable ? nil : CardAction(Labels.checkAgain) { sensors.refresh() }, back: { panel.showsSensors = false; sensors.reset() }, menu: [CardAction(Labels.refresh) { sensors.reset() }])
    }
    /// What has ended can't be opened: there is nothing left to do about it.
    @ViewBuilder func sensorRow(_ use: SensorUse) -> some View {
        if use.isOn {
            RowButton(name: Labels.sensorName(use), detail: Labels.sensorRowDetail(use)) { sensorIcon(use) } run: { sensors.open(use) }
        } else { GroupRow(name: Labels.sensorName(use), detail: Labels.sensorRowDetail(use)) { sensorIcon(use) } trailing: { EmptyView() } }
    }
    @ViewBuilder private func sensorIcon(_ use: SensorUse) -> some View {
        if let blocker = use.blocker { BlockerIcon(blocker: blocker, size: Theme.rowIcon) } else { SymbolTile(symbol: "video.fill", tint: .warm) }
    }

    /// Everything the panel shows about one app that uses them.
    var sensorCard: CardInfo {
        let mood = sensors.state.mood
        func scene(_ use: SensorUse) -> SceneSpec { SceneSpec(.sensor(use.sensors.first), use.blocker.map { [$0] } ?? [], mood: mood) }
        switch sensors.state {
        case .idle: return sensorPage
        case .shown(let use, let note):
            var card = CardInfo(id: "sensor-shown", scene: scene(use), headline: Labels.sensorHeadline(use), line: Labels.sensorExplain(use), note: note, back: { sensors.reset() }, processes: use.blocker?.processes ?? [])
            if let sensor = use.sensors.first { card.link = CardAction(Labels.sensorAllowed) { sensors.openSettings(sensor) }; card.linkIsBelow = true }
            if let blocker = use.blocker, let target = blocker.quitTarget {
                card.main = CardAction(Labels.sensorQuit(blocker)) { sensors.quit() }
                if blocker.canBeShown { card.quiet = CardAction(Labels.show(blocker.displayName)) { sensors.show(target) } }
            } else { card.main = CardAction(Labels.done) { sensors.reset() } }
            return card
        case .waiting(let use, let blocker, let stage):
            return .waiting(blocker, stage, scene: scene(use), text: Labels.waitingForSensor(use, blocker, stage), panel: panel,
                            onShow: { sensors.show($0) }, onStop: { sensors.stopWaiting() }, onForce: { sensors.forceQuit(userConfirmed: true) })
        case .checking(let use):
            return CardInfo(id: "sensor-checking", scene: scene(use), headline: Labels.checkingSensors, line: "\(Labels.sleepReleasedHeadline(use.blocker?.displayName ?? "")).").brief
        case .released(let use, let left):
            // The light on the picture goes off only when nobody uses it any more.
            let isOff = !left.on.contains { !Set($0.sensors).isDisjoint(with: use.sensors) }
            return CardInfo(id: "sensor-released", scene: SceneSpec(.sensor(isOff ? nil : use.sensors.first), mood: mood), headline: Labels.sleepReleasedHeadline(use.blocker?.displayName ?? ""), line: Labels.sensorReleased(use, left), main: CardAction(Labels.done) { sensors.reset() })
        }
    }
}
