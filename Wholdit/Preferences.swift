import AppKit
import Combine
import ServiceManagement
import WholditKit

/// The few things Wholdit remembers.
@MainActor final class Preferences: ObservableObject {
    /// `byHand` is macOS 12, which has no way for an app to add itself.
    enum LoginItem { case off, on, needsApproval, byHand }

    @Published var playsPop: Bool { didSet { store.set(playsPop, forKey: "playsPop"); if playsPop { pop() } } }
    @Published var hasSeenWelcome: Bool { didSet { store.set(hasSeenWelcome, forKey: "hasSeenWelcome") } }
    /// The size the user gave the window. Without a height it is as tall as what it shows.
    @Published var width: CGFloat { didSet { store.set(Double(width), forKey: "width") } }
    @Published var startHeight: CGFloat? { didSet { save(startHeight, "startHeight") } }
    @Published var cardHeight: CGFloat? { didSet { save(cardHeight, "cardHeight") } }
    var hasOwnSize: Bool { width != Theme.width || startHeight != nil || cardHeight != nil }
    @Published var loginItem: LoginItem
    @Published var loginFailed = false

    private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        playsPop = store.bool(forKey: "playsPop") // off until someone turns it on
        hasSeenWelcome = store.bool(forKey: "hasSeenWelcome")
        let height = { (key: String) -> CGFloat? in (store.object(forKey: key) as? Double).map { max(Theme.lowestHeight, CGFloat($0)) } }
        width = (store.object(forKey: "width") as? Double).map { min(max($0, Theme.widths.lowerBound), Theme.widths.upperBound) } ?? Theme.width
        startHeight = height("startHeight")
        cardHeight = height("cardHeight")
        loginItem = .off
    }
    private func save(_ height: CGFloat?, _ key: String) { if let height { store.set(Double(height), forKey: key) } else { store.removeObject(forKey: key) } }

    /// macOS keeps the real answer, and people can change it in System Settings.
    func refreshLoginItem() {
        guard #available(macOS 13, *), !OlderMac.isPretended else { return loginItem = .byHand }
        loginItem = switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        default: .off
        }
    }

    func setOpensAtLogin(_ wanted: Bool) {
        guard #available(macOS 13, *) else { return }
        loginFailed = false
        do { try wanted ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch { loginFailed = true }
        refreshLoginItem()
        if loginItem == .needsApproval || wanted == (loginItem == .on) { loginFailed = false }
    }
    func openLoginSettings() {
        if #available(macOS 13, *), loginItem != .byHand { SMAppService.openSystemSettingsLoginItems() } else { NSWorkspace.shared.open(Labels.loginItemSettings) }
    }

    func pop() {
        guard playsPop, let sound = NSSound(named: "Pop") else { return }
        sound.volume = 0.5
        sound.play()
    }
}
