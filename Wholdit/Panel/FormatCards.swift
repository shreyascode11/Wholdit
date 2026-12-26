import SwiftUI
import WholditKit

extension PanelView {
    var formatCard: CardInfo {
        let state = format.state
        func card(_ id: String, _ drive: URL?) -> CardInfo { CardInfo(id: "format-\(id)", scene: SceneSpec(.drive(drive), mood: state.mood), headline: Labels.formatHeadline(state), line: Labels.formatLine(state), note: Labels.formatNote(state), back: { format.hide() }) }
        let stop = CardAction(Labels.stopCopy) { format.stop() }
        switch state {
        case .idle: return startCard
        case .shown(let volume):
            var card = card("shown", volume.url)
            let canChange = volume.fit.map { !$0.windowsCanUse || $0.format == .ntfs && !$0.macCanWrite } ?? false
            if canChange { card.list = AnyView(StepList(steps: Labels.formatPlan)); card.main = CardAction(Labels.makeItWork, chooseCopyPlace) } else { card.main = CardAction(Labels.done) { format.hide() } }
            // For files that are too big for it.
            if volume.fit?.worksOnBoth == true, volume.fit?.biggestFile != nil { card.menu = [CardAction(Labels.changeToExFAT, chooseCopyPlace)] }
            return card
        case .measuring(let volume):
            var card = card("measuring", volume.url).brief
            card.quiet = stop
            return card
        case .copying(let volume, let progress, _):
            var card = card("copying", volume.url)
            card.list = AnyView(CopyBar(progress: progress)); card.quiet = stop
            return card
        case .rechecking(let copy):
            var card = card("rechecking", copy.volume.url).brief
            card.quiet = stop
            return card
        case .saved(let copy, _):
            var card = card("saved", copy.volume.url)
            card.list = AnyView(StepList(steps: Labels.eraseSteps(copy.volume)))
            card.quiet = show(copy.folder); card.main = CardAction(Labels.openDiskUtility) { format.prepareToErase(openDiskUtility) }
            card.menu = [CardAction(Labels.forgetCopy) { format.forget() }]
            return card
        case .erased(let copy, let volume):
            var card = card("erased", volume.url)
            card.quiet = show(copy.folder); card.main = CardAction(Labels.copyBack) { format.copyBack() }
            card.menu = [CardAction(Labels.forgetCopy) { format.forget() }]
            return card
        case .finished(let volume, let copy):
            var card = card("finished", volume.url)
            card.back = nil
            card.quiet = show(copy.folder); card.main = CardAction(Labels.done) { format.hide() }
            return card
        case .failed(let volume, let trouble, let copy, let unfinished):
            var card = card("failed", volume.url)
            if trouble == .nothingOnIt {
                card.list = AnyView(StepList(steps: Array(Labels.eraseSteps(volume).dropLast()))); card.main = CardAction(Labels.openDiskUtility, openDiskUtility)
            } else {
                card.main = CardAction(Labels.back) { format.back() }
                card.quiet = (copy?.folder ?? unfinished).map(show)
            }
            return card
        }
    }

    private func show(_ folder: URL) -> CardAction { CardAction(Labels.showCopy) { NSWorkspace.shared.activateFileViewerSelecting([folder]) } }
    /// The steps have to stay readable beside it.
    private func openDiskUtility() {
        panel.stayInFront(for: 20) // it can take long to open
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Disk Utility.app"))
    }
    private func chooseCopyPlace() {
        let picker = NSOpenPanel()
        (picker.canChooseDirectories, picker.canChooseFiles, picker.canCreateDirectories) = (true, false, true)
        picker.message = Labels.chooseCopyPlace
        picker.prompt = Labels.copyHere
        picker.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        picker.level = .modalPanel // above our own floating panel
        NSApp.activate()
        if picker.runModal() == .OK, let folder = picker.url { format.save(in: folder) }
    }
}

/// What happens, one after the other.
private struct StepList: View {
    let steps: [String]
    var body: some View {
        GroupSurface {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: Theme.gap) {
                    Text("\(i + 1)").fontWeight(.semibold).monospacedDigit().foregroundStyle(Theme.link)
                    Text(step).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, Theme.tight * 2).frame(maxWidth: .infinity, alignment: .leading).lined().accessibilityElement(children: .combine)
            }
        }
    }
}

private struct CopyBar: View {
    let progress: CopyProgress
    var body: some View {
        VStack(spacing: Theme.tight * 2) {
            // The one from macOS turns grey while another app is in front, and that is where people are during a long copy.
            GeometryReader { room in
                Capsule().fill(Theme.subtle).overlay(alignment: .leading) { Capsule().fill(Theme.accent).frame(width: max(room.size.height, room.size.width * progress.fraction)) }
            }
            .frame(height: 8).padding(.vertical, Theme.tight).accessibilityElement().accessibilityLabel(Labels.copyProgress).accessibilityValue(Labels.percent(progress))
            Text(Labels.dontUnplug).font(Theme.detail).foregroundStyle(Theme.quiet).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}
