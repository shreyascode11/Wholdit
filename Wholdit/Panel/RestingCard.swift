import SwiftUI
import WholditKit

extension PanelView {
    var startCard: CardInfo {
        CardInfo(id: "start", scene: SceneSpec(), headline: Labels.whatsStuck, list: AnyView(VStack(alignment: .leading, spacing: Theme.gap) {
            RestingCard(model: model, ports: ports, sleep: sleep, sounds: sounds, focus: focus, preferences: preferences, isOver: panel.isOver, rowsShown: panel.rowsShown(portsOpen: preferences.showsPorts, jumps: focus.jumps.count), onChoose: onChoose, onTrash: { files.checkTrash() })
        }))
    }
}

struct RestingCard: View {
    let model: DriveModel
    let ports: PortModel
    let sleep: SleepModel
    let sounds: SoundModel
    let focus: FocusModel
    let preferences: Preferences
    let isOver: Bool
    let rowsShown: Double
    let onChoose: ([URL]) -> Void
    let onTrash: () -> Void

    var body: some View {
        dropArea
        SectionGroup(title: Labels.drives) {
            if model.drives.isEmpty { GroupNote(Labels.noDrives) } else { GroupRows(items: model.drives, shown: rowsShown, row: row) }
        }
        if !focus.jumps.isEmpty { FocusSection(focus: focus, rowsShown: rowsShown.isInfinite ? rowsShown : 1.5) }
        SleepSection(sleep: sleep, rowsShown: rowsShown.isInfinite ? rowsShown : min(rowsShown, 2.5))
        SoundSection(sounds: sounds, most: rowsShown.isInfinite ? 6 : 2)
        PortsSection(ports: ports, rowsShown: rowsShown, isOpen: preferences.showsPorts) { preferences.showsPorts.toggle() }
    }

    private func choose() {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.resolvesAliases = false // or a shortcut would be swapped for its original
        picker.message = Labels.chooseHint
        picker.prompt = Labels.choose
        picker.level = .modalPanel // above our own floating panel
        NSApp.activate()
        if picker.runModal() == .OK { onChoose(picker.urls) }
    }

    /// The whole window takes drops. This shows that it does, and offers a click instead.
    private var dropArea: some View {
        VStack(spacing: Theme.tight * 2) {
            Text(isOver ? Labels.dropNow : Labels.dropHint).foregroundStyle(isOver ? Color.primary : Theme.quiet)
            HStack(spacing: Theme.tight * 2) {
                Button(Labels.chooseFile, action: choose)
                Button(Labels.checkTrash, action: onTrash)
            }
            .buttonStyle(PanelButtonStyle())
        }
        .padding(.vertical, Theme.gap)
        .frame(maxWidth: .infinity)
        .background(isOver ? Theme.accent.opacity(0.12) : .clear, in: .rect(cornerRadius: Theme.groupCorner))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.groupCorner)
                .strokeBorder(isOver ? Theme.accent : Theme.outline, style: StrokeStyle(lineWidth: isOver ? 2 : 1, dash: [4, 4])).accessibilityHidden(true)
        }
    }

    private func row(_ drive: Volume) -> some View {
        GroupRow(name: Sentences.clean(drive.name), detail: model.companions[drive.id].flatMap { $0.isEmpty ? nil : Labels.alsoEjects($0) }) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: drive.url.path)).resizable().frame(width: 24, height: 24)
        } trailing: {
            Button(Labels.eject) { model.eject(drive) }.buttonStyle(PanelButtonStyle()).accessibilityLabel(Labels.ejectName(drive.name))
        }
    }
}
