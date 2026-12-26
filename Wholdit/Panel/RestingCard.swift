import SwiftUI
import WholditKit

struct RestingCard: View {
    let model: DriveModel
    let ports: PortModel
    let isOver: Bool
    let rowsShown: Double
    let onChoose: ([URL]) -> Void
    let onSettings: () -> Void

    var body: some View {
        Message(title: Labels.whatsStuck, text: isOver ? Labels.dropNow : Labels.dropHint)
        Button(Labels.chooseFile, action: choose).buttonStyle(PanelButtonStyle(fills: true))
        VStack(alignment: .leading, spacing: Theme.tight) {
            Text(Labels.drives).font(Theme.detail.weight(.semibold)).foregroundStyle(Theme.quiet).accessibilityAddTraits(.isHeader)
            if model.drives.isEmpty {
                Text(Labels.noDrives).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true).padding(.vertical, Theme.tight)
            } else if Double(model.drives.count) > rowsShown {
                ScrollView { rows }.frame(height: Theme.row * rowsShown)
            } else {
                rows
            }
        }
        PortsSection(ports: ports, rowsShown: rowsShown)
        HStack {
            Button(Labels.settings, action: onSettings).buttonStyle(QuietButtonStyle()).keyboardShortcut(",")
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
