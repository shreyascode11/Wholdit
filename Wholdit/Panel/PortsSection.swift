import SwiftUI
import WholditKit

/// The ports part of the start screen: one line until it is unfolded, because most people never need it.
struct PortsSection: View {
    let ports: PortModel
    let rowsShown: Double
    let isOpen: Bool
    let onToggle: () -> Void
    @ViewState private var showsSystem: Bool
    @ViewState private var typed: String

    init(ports: PortModel, rowsShown: Double = 4.5, isOpen: Bool = true, showsSystem: Bool = false, typed: String = "", onToggle: @escaping () -> Void = {}) {
        self.ports = ports
        self.rowsShown = rowsShown
        self.isOpen = isOpen
        self.onToggle = onToggle
        _showsSystem = ViewState(initialValue: showsSystem)
        _typed = ViewState(initialValue: typed)
    }

    var body: some View {
        GroupSurface {
            HStack(spacing: Theme.tight) {
                Button(action: onToggle) {
                    HStack(spacing: Theme.gap) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Labels.ports).font(Theme.body).foregroundStyle(Color.primary)
                            Text(Labels.portsSummary(ports.list)).monospacedDigit()
                        }
                        Spacer(minLength: 0)
                        if !isOpen { Image(systemName: "chevron.right").frame(width: 24) }
                    }
                    .frame(minHeight: Theme.row).contentShape(.rect)
                }
                .buttonStyle(QuietButtonStyle()).accessibilityLabel(Labels.ports).accessibilityValue("\(Labels.portsSummary(ports.list)). \(isOpen ? Labels.shown : Labels.hidden)")
                if isOpen {
                    Button { ports.refresh() } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(QuietButtonStyle()).help(Labels.refresh).accessibilityLabel(Labels.refresh)
                    Button(action: onToggle) { Image(systemName: "chevron.down") }.buttonStyle(QuietButtonStyle()).focusable(false).accessibilityHidden(true)
                }
            }
            if isOpen {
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
    }

    @ViewBuilder private func found(_ list: PortList) -> some View {
        let shown = list.mine + (showsSystem ? list.system : [])
        if !list.isReliable { sentence(Labels.portsFailed) } else if list.mine.isEmpty { sentence(Labels.noPorts) }
        GroupRows(items: shown, shown: rowsShown, row: row)
        if !list.system.isEmpty {
            Button(Labels.systemPorts(list.system.count, isShown: showsSystem)) { showsSystem.toggle() }.buttonStyle(QuietButtonStyle())
        }
    }

    private func sentence(_ text: String) -> some View {
        Text(text).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true).padding(.vertical, Theme.tight)
    }

    private func row(_ report: PortReport) -> some View {
        GroupRow(name: Labels.portRow(report), detail: Labels.portRowDetail(report)) {
            Text(String(report.port)).font(Theme.monoBody).frame(width: 44, alignment: .leading)
        } trailing: {
            // Opens the card. Nothing is closed from the list.
            Button(Labels.portRowButton(report)) { ports.check(report.port) }
                .buttonStyle(PanelButtonStyle()).accessibilityLabel(Labels.portRowSpoken(report))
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
        .padding(.vertical, Theme.tight * 2)
    }

    private func submit() { ports.check(typed: typed) }
}
