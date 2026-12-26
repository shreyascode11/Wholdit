import SwiftUI
import WholditKit

struct RestingCard: View {
    let model: DriveModel
    let ports: PortModel
    let isOver: Bool
    let onChoose: ([URL]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.tight) {
            Text(Labels.whatsStuck).font(Theme.headline).accessibilityAddTraits(.isHeader)
            Text(isOver ? Labels.dropNow : Labels.dropHint).foregroundStyle(Theme.quiet)
        }
        Button(Labels.chooseFile, action: choose).buttonStyle(PanelButtonStyle(fills: true))
        VStack(alignment: .leading, spacing: Theme.tight) {
            Text(Labels.drives).font(Theme.detail.weight(.semibold)).foregroundStyle(Theme.quiet).accessibilityAddTraits(.isHeader)
            if model.drives.isEmpty {
                Text(Labels.noDrives).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true).padding(.vertical, Theme.tight)
            } else if model.drives.count > 5 {
                ScrollView { rows }.frame(height: Theme.row * 5.5)
            } else {
                rows
            }
        }
        PortsSection(ports: ports)
        HStack {
            Spacer()
            Button(Labels.quitWholdit) { NSApp.terminate(nil) }.buttonStyle(QuietButtonStyle()).keyboardShortcut("q")
        }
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

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(model.drives) { drive in
                HStack(spacing: Theme.gap) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: drive.url.path)).resizable().frame(width: 24, height: 24).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Sentences.clean(drive.name)).lineLimit(1).truncationMode(.middle).help(Sentences.clean(drive.name))
                        if let others = model.companions[drive.id], !others.isEmpty {
                            Text(Labels.alsoEjects(others)).font(Theme.detail).foregroundStyle(Theme.quiet).lineLimit(2)
                        }
                    }
                    Spacer(minLength: Theme.gap)
                    Button(Labels.eject) { model.eject(drive) }.buttonStyle(PanelButtonStyle()).accessibilityLabel(Labels.ejectName(drive.name))
                }
                .frame(minHeight: Theme.row)
            }
        }
    }
}
