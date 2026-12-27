import SwiftUI
import WholditKit

extension PanelView {
    var settingsCard: CardInfo {
        CardInfo(id: CardInfo.settingsID, scene: SceneSpec(), headline: Labels.settings, list: AnyView(SettingsList(preferences: preferences, update: update, onNormalSize: onNormalSize, onTour: onTour)), main: CardAction(Labels.done) { panel.showsSettings = false; update.forgetAnswer() })
    }
}

private struct SettingsList: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var update: UpdateModel
    let onNormalSize: () -> Void
    let onTour: () -> Void

    var body: some View {
        VStack(spacing: Theme.gap) {
            GroupSurface {
                LoginRows(preferences: preferences)
                GroupRow(name: Labels.popSound, nameLines: 2, isNameSpoken: false) { EmptyView() } trailing: { PanelSwitch(title: Labels.popSound, isOn: $preferences.playsPop) }
                GroupRow(name: Labels.windowSize, detail: Labels.windowSizeHint) { EmptyView() } trailing: {
                    Button(Labels.normalSize, action: onNormalSize).buttonStyle(PanelButtonStyle()).disabled(!preferences.hasOwnSize).accessibilityLabel(Labels.resetWindowSize)
                }
            }
            GroupSurface {
                GroupRow(name: Labels.version(update.current), detail: Labels.updateStatus(update)) { EmptyView() } trailing: {
                    if update.available != nil { UpdateButton() } else { Button(Labels.checkNow) { Task { await update.checkNow() } }.buttonStyle(PanelButtonStyle()).disabled(update.isChecking) }
                }
                GroupRow(name: Labels.looksForUpdates, detail: Labels.looksForUpdatesHint, isNameSpoken: false) { EmptyView() } trailing: { PanelSwitch(title: Labels.looksForUpdates, isOn: $update.isOn) }
                    .onNew(update.isOn) { _ in Task { await update.checkIfDue() } }
                VStack(alignment: .leading, spacing: Theme.tight) {
                    Text(Labels.about).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: Theme.padding) {
                        Button(Labels.showTour, action: onTour).buttonStyle(LinkButtonStyle())
                        Link(Labels.sourceCode, destination: Labels.sourceURL).font(Theme.bodyStrong).foregroundStyle(Theme.link)
                    }
                    .padding(.top, Theme.tight)
                }
                .padding(.vertical, Theme.gap).frame(maxWidth: .infinity, alignment: .leading).lined()
            }
        }
    }
}

/// Opens the website. Wholdit downloads nothing by itself.
struct UpdateButton: View {
    var body: some View {
        Button(Labels.getUpdate) { NSWorkspace.shared.open(UpdateCheck.downloadURL) }.buttonStyle(PanelButtonStyle()).help(Labels.getUpdateHint).accessibilityHint(Labels.getUpdateHint)
    }
}

/// The switch for opening at login, and what macOS says about it.
struct LoginRows: View {
    @ObservedObject var preferences: Preferences

    var body: some View {
        let hasNews = preferences.loginItem == .needsApproval || preferences.loginFailed
        if preferences.loginItem == .byHand {
            GroupRow(name: Labels.openAtLogin, detail: Labels.addLoginItemYourself) { EmptyView() } trailing: { EmptyView() }
            Button(Labels.openSettings) { preferences.openLoginSettings() }.buttonStyle(PanelButtonStyle()).padding(.bottom, Theme.gap)
        } else {
            GroupRow(name: Labels.openAtLogin, detail: hasNews ? nil : Labels.welcomeLogin, isNameSpoken: false) { EmptyView() } trailing: {
                PanelSwitch(title: Labels.openAtLogin, isOn: Binding { preferences.loginItem != .off } set: { preferences.setOpensAtLogin($0) })
            }
        }
        if preferences.loginItem == .needsApproval {
            GroupNote(Labels.loginNeedsApproval)
            Button(Labels.openSettings) { preferences.openLoginSettings() }.buttonStyle(PanelButtonStyle()).padding(.bottom, Theme.gap)
        } else if preferences.loginFailed { GroupNote(Labels.loginFailed) }
    }
}

private struct PanelSwitch: View {
    let title: String
    @Binding var isOn: Bool
    var body: some View { Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(SwitchToggleStyle()).switchColor().accessibilityLabel(title) }
}
