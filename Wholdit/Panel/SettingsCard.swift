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
        VStack(spacing: Theme.gap) {
            GroupSurface {
                LoginRows(preferences: preferences)
                GroupRow(name: Labels.popSound, nameLines: 2, isNameSpoken: false) { EmptyView() } trailing: { PanelSwitch(title: Labels.popSound, isOn: $preferences.playsPop) }
                GroupRow(name: Labels.windowSize, detail: Labels.windowSizeHint) { EmptyView() } trailing: {
                    Button(Labels.normalSize, action: onNormalSize).buttonStyle(PanelButtonStyle()).disabled(!preferences.hasOwnSize).accessibilityLabel(Labels.resetWindowSize)
                }
            }
            GroupSurface {
                VStack(alignment: .leading, spacing: Theme.tight) {
                    Text(Labels.version(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")).font(Theme.bodyStrong)
                    Text(Labels.about).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                    Link(Labels.sourceCode, destination: Labels.sourceURL).foregroundStyle(Theme.link).padding(.top, Theme.tight)
                }
                .padding(.vertical, Theme.gap)
            }
        }
    }
}

private struct WelcomeList: View {
    let preferences: Preferences
    var body: some View { GroupSurface { LoginRows(preferences: preferences) } }
}

/// The switch for opening at login, and what macOS says about it.
private struct LoginRows: View {
    let preferences: Preferences

    var body: some View {
        let hasNews = preferences.loginItem == .needsApproval || preferences.loginFailed
        GroupRow(name: Labels.openAtLogin, detail: hasNews ? nil : Labels.welcomeLogin, isNameSpoken: false) { EmptyView() } trailing: {
            PanelSwitch(title: Labels.openAtLogin, isOn: Binding { preferences.loginItem != .off } set: { preferences.setOpensAtLogin($0) })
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
    var body: some View { Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(Theme.accent).accessibilityLabel(title) }
}
