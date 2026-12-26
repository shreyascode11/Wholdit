import SwiftUI
import WholditKit

/// The ports part of the resting card: who uses what, and a field to ask about one number.
struct PortsSection: View {
    let ports: PortModel
    let rowsShown: Double
    @ViewState private var showsSystem: Bool
    @ViewState private var typed: String

    init(ports: PortModel, rowsShown: Double = 4.5, showsSystem: Bool = false, typed: String = "") {
        self.ports = ports
        self.rowsShown = rowsShown
        _showsSystem = ViewState(initialValue: showsSystem)
        _typed = ViewState(initialValue: typed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.tight) {
            HStack {
                Text(Labels.ports).font(Theme.detail.weight(.semibold)).foregroundStyle(Theme.quiet).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { ports.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(QuietButtonStyle()).padding(.trailing, -Theme.tight).help(Labels.refresh).accessibilityLabel(Labels.refresh)
            }
            if let list = ports.list { found(list) } else {
                HStack(spacing: Theme.tight * 2) {
                    ProgressView().controlSize(.small)
                    Text(Labels.lookingForPorts).foregroundStyle(Theme.quiet)
                }
                .frame(minHeight: Theme.row)
            }
            checkAnother
        }
    }

    @ViewBuilder private func found(_ list: PortList) -> some View {
        let shown = list.mine + (showsSystem ? list.system : [])
        if !list.isReliable { sentence(Labels.portsFailed) } else if list.mine.isEmpty { sentence(Labels.noPorts) }
        // Half a row stays visible at the bottom, as a sign that there is more.
        if Double(shown.count) > rowsShown { ScrollView { rows(shown) }.frame(height: Theme.row * rowsShown) } else { rows(shown) }
        if !list.system.isEmpty {
            Button(Labels.systemPorts(list.system.count, isShown: showsSystem)) { showsSystem.toggle() }.buttonStyle(QuietButtonStyle())
        }
    }

    private func sentence(_ text: String) -> some View {
        Text(text).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true).padding(.vertical, Theme.tight)
    }

    private func rows(_ reports: [PortReport]) -> some View {
        VStack(spacing: 0) {
            ForEach(reports) { report in
                HStack(spacing: Theme.gap) {
                    Text(String(report.port)).font(Theme.monoBody).frame(width: 44, alignment: .leading)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Labels.portRow(report)).lineLimit(1).truncationMode(.middle).help(Labels.portRow(report))
                        if let tool = Labels.portRowDetail(report) { Text(tool).font(Theme.detail).foregroundStyle(Theme.quiet).lineLimit(1) }
                    }
                    Spacer(minLength: Theme.tight)
                    // Opens the card. Nothing is closed from the list.
                    Button(Labels.portRowButton(report)) { ports.check(report.port) }
                        .buttonStyle(PanelButtonStyle()).accessibilityLabel(Labels.portRowSpoken(report))
                }
                .frame(minHeight: Theme.row)
            }
        }
    }

    private var checkAnother: some View {
        VStack(alignment: .leading, spacing: Theme.tight) {
            HStack(spacing: Theme.tight * 2) {
                Text(Labels.checkAnother).accessibilityHidden(true)
                Spacer(minLength: 0)
                TextField(Labels.checkAnother, text: $typed, prompt: Text(Labels.portExample))
                    .textFieldStyle(.roundedBorder).font(Theme.monoBody).frame(width: 72)
                    .accessibilityLabel(Labels.checkAnother)
                    .onSubmit(submit)
                    .onChange(of: typed) { ports.clearTypedError() }
                Button(Labels.check, action: submit).buttonStyle(PanelButtonStyle()).disabled(typed.isEmpty)
            }
            if let error = ports.typedError {
                HStack(alignment: .firstTextBaseline, spacing: Theme.tight) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning).accessibilityHidden(true)
                    Text(error)
                }
                .font(Theme.detail)
            }
            Text(Labels.hiddenPorts).font(Theme.detail).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, Theme.tight)
    }

    private func submit() { ports.check(typed: typed) }
}
