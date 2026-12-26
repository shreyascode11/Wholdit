import SwiftUI
import WholditKit

struct SettingsCard: View {
    @Bindable var preferences: Preferences
    let onNormalSize: () -> Void
    let onDone: () -> Void

    var body: some View {
        Text(Labels.settings).font(Theme.headline).frame(maxWidth: .infinity).accessibilityAddTraits(.isHeader)
        VStack(alignment: .leading, spacing: Theme.tight * 2) {
            row(Labels.openAtLogin, isOn: Binding { preferences.loginItem != .off } set: { preferences.setOpensAtLogin($0) })
            if preferences.loginItem == .needsApproval {
                note(Labels.loginNeedsApproval)
                Button(Labels.openSettings) { preferences.openLoginSettings() }.buttonStyle(PanelButtonStyle())
            } else { note(preferences.loginFailed ? Labels.loginFailed : Labels.welcomeLogin) }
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
            Link(Labels.sourceCode, destination: Labels.sourceURL).foregroundStyle(Theme.accent).padding(.top, Theme.tight)
        }
        Actions { EmptyView() } main: { Button(Labels.done, action: onDone) }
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

/// Shown once, the first time Wholdit opens.
struct WelcomeCard: View {
    let preferences: Preferences
    let onPractice: () -> Bool
    let onSkip: () -> Void
    @ViewState private var failed = false

    var body: some View {
        Message(title: Labels.welcome, text: failed ? Labels.practiceFailed : Labels.welcomeText)
        GroupSurface {
            GroupRow(name: Labels.openAtLogin, detail: preferences.loginItem == .needsApproval || preferences.loginFailed ? nil : Labels.welcomeLogin) { EmptyView() } trailing: {
                Toggle(Labels.openAtLogin, isOn: Binding { preferences.loginItem != .off } set: { preferences.setOpensAtLogin($0) })
                    .labelsHidden().toggleStyle(.switch).tint(Theme.accent).accessibilityLabel(Labels.openAtLogin)
            }
            .padding(.vertical, Theme.tight)
            if preferences.loginItem == .needsApproval {
                GroupNote(Labels.loginNeedsApproval)
                Button(Labels.openSettings) { preferences.openLoginSettings() }.buttonStyle(PanelButtonStyle()).padding(.bottom, Theme.tight * 2)
            } else if preferences.loginFailed { GroupNote(Labels.loginFailed) }
        }
        Actions { Button(Labels.skip, action: onSkip).keyboardShortcut(.cancelAction) } main: { Button(Labels.tryPractice) { failed = !onPractice() }.disabled(failed) }
    }
}
