import SwiftUI
import WholditKit

extension PanelView {
    var settingsCard: CardInfo {
        CardInfo(id: CardInfo.settingsID, scene: SceneSpec(), headline: Labels.settings, list: AnyView(SettingsList(preferences: preferences, onNormalSize: onNormalSize)), main: CardAction(Labels.done) { panel.showsSettings = false })
    }
    /// Shown once, the first time Wholdit opens.
    var welcomeCard: CardInfo {
        CardInfo(id: "welcome", scene: SceneSpec(), headline: Labels.welcome, line: panel.practiceFailed ? Labels.practiceFailed : Labels.welcomeText, list: AnyView(WelcomeList(preferences: preferences)),
                 quiet: CardAction(Labels.skip, cancels: true) { preferences.hasSeenWelcome = true },
                 main: CardAction(Labels.tryPractice, isEnabled: !panel.practiceFailed) {
                     guard let file = Practice.make() else { panel.practiceFailed = true; return }
                     preferences.hasSeenWelcome = true
                     files.check([file])
                 })
    }
}

private struct SettingsList: View {
    @Bindable var preferences: Preferences
    let onNormalSize: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
        VStack(alignment: .leading, spacing: Theme.gap) {
            VStack(alignment: .leading, spacing: 2) {
                row(Labels.openAtLogin, isOn: Binding { preferences.loginItem != .off } set: { preferences.setOpensAtLogin($0) })
                if preferences.loginItem == .needsApproval {
                    note(Labels.loginNeedsApproval)
                    Button(Labels.openSettings) { preferences.openLoginSettings() }.buttonStyle(PanelButtonStyle()).padding(.top, Theme.tight)
                } else { note(preferences.loginFailed ? Labels.loginFailed : Labels.welcomeLogin) }
            }
            row(Labels.popSound, isOn: $preferences.playsPop)
            HStack(spacing: Theme.gap) {
                VStack(alignment: .leading, spacing: 0) { Text(Labels.windowSize); note(Labels.windowSizeHint) }.frame(maxWidth: .infinity, alignment: .leading)
                Button(Labels.normalSize, action: onNormalSize).buttonStyle(PanelButtonStyle()).disabled(!preferences.hasOwnSize).accessibilityLabel(Labels.resetWindowSize)
            }
        }
        Divider()
        VStack(alignment: .leading, spacing: Theme.tight) {
            Text(Labels.version(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")).font(Theme.bodyStrong)
            Text(Labels.about).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            Link(Labels.sourceCode, destination: Labels.sourceURL).foregroundStyle(Theme.link).padding(.top, Theme.tight)
        }
        }
    }

    private func row(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: Theme.gap) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
            Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch).tint(Theme.accent).accessibilityLabel(title)
        }
        .frame(minHeight: 28)
    }
    private func note(_ text: String) -> some View { Text(text).font(Theme.detail).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }
}

private struct WelcomeList: View {
    let preferences: Preferences

    var body: some View {
        GroupSurface {
            GroupRow(name: Labels.openAtLogin, detail: preferences.loginItem == .needsApproval || preferences.loginFailed ? nil : Labels.welcomeLogin) { EmptyView() } trailing: {
                Toggle(Labels.openAtLogin, isOn: Binding { preferences.loginItem != .off } set: { preferences.setOpensAtLogin($0) })
                    .labelsHidden().toggleStyle(.switch).tint(Theme.accent).accessibilityLabel(Labels.openAtLogin)
            }
            if preferences.loginItem == .needsApproval {
                GroupNote(Labels.loginNeedsApproval)
                Button(Labels.openSettings) { preferences.openLoginSettings() }.buttonStyle(PanelButtonStyle()).padding(.bottom, Theme.tight * 2)
            } else if preferences.loginFailed { GroupNote(Labels.loginFailed) }
        }
    }
}
