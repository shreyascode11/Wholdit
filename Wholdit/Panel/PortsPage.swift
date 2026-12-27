import SwiftUI
import WholditKit

extension PanelView {
    /// The full list, one click away from the start screen, because most people never need it.
    var portsPage: CardInfo {
        CardInfo(id: "ports", scene: SceneSpec(.port(nil), mood: ports.list == nil ? .looking : ports.list?.isReliable == false ? .sorry : .idle), headline: Labels.ports, line: Labels.portsLine(ports.list),
                 list: AnyView(PortsList(ports: ports)), main: ports.list?.isReliable == false ? CardAction(Labels.checkAgain) { ports.refresh() } : nil, back: { panel.showsPorts = false }, menu: [CardAction(Labels.refresh) { ports.refresh() }])
    }
}

private struct PortsList: View {
    @ObservedObject var ports: PortModel
    @ViewState private var showsSystem = false
    @ViewState private var typed = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            if let list = ports.list {
                let shown = list.mine + (showsSystem ? list.system : [])
                if !shown.isEmpty { GroupSurface { LongList(count: shown.count, most: 6) { ForEach(shown, id: \.port, content: row) } } }
                if !list.system.isEmpty {
                    Button(Labels.systemPorts(list.system.count, isShown: showsSystem)) { showsSystem.toggle() }.buttonStyle(QuietButtonStyle()).padding(.leading, Theme.gap) // level with the text in the groups
                }
            }
            GroupSurface { checkAnother }
        }
    }

    private func row(_ report: PortReport) -> some View {
        RowButton(name: Labels.portRow(report), detail: Labels.portRowDetail(report)) {
            Text(String(report.port)).font(Theme.monoBody).frame(width: 44, alignment: .leading).accessibilityHidden(false)
        } run: { ports.check(report.port) }
            .accessibilityLabel(Labels.portRowSpoken(report))
    }

    private var checkAnother: some View {
        VStack(alignment: .leading, spacing: Theme.tight * 2) {
            HStack(spacing: Theme.tight * 2) {
                Text(Labels.checkAnother).accessibilityHidden(true)
                Spacer(minLength: 0)
                TextField(Labels.checkAnother, text: $typed, prompt: Text(Labels.portExample))
                    .textFieldStyle(.roundedBorder).font(Theme.monoBody).frame(width: 72)
                    .accessibilityLabel(Labels.checkAnother)
                    .onSubmit(submit)
                    .onNew(typed) { _ in ports.clearTypedError() }
                Button(Labels.check, action: submit).buttonStyle(PanelButtonStyle()).disabled(typed.isEmpty)
            }
            if let error = ports.typedError { NoteLine(text: error).font(Theme.detail) }
            Text(Labels.hiddenPorts).font(Theme.detail).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Theme.tight * 2)
    }

    private func submit() { ports.check(typed: typed) }
}
