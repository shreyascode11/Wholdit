import AppKit
import Observation
import ServiceManagement

/// The few things Wholdit remembers.
@MainActor @Observable final class Preferences {
    enum LoginItem { case off, on, needsApproval }

    var playsPop: Bool { didSet { store.set(playsPop, forKey: "playsPop"); if playsPop { pop() } } }
    var hasSeenWelcome: Bool { didSet { store.set(hasSeenWelcome, forKey: "hasSeenWelcome") } }
    /// Whether the ports are unfolded on the start screen.
    var showsPorts: Bool { didSet { store.set(showsPorts, forKey: "showsPorts") } }
    /// The size the user gave the window. Without a height it is as tall as what it shows.
    var width: CGFloat { didSet { store.set(Double(width), forKey: "width") } }
    var startHeight: CGFloat? { didSet { save(startHeight, "startHeight") } }
    var cardHeight: CGFloat? { didSet { save(cardHeight, "cardHeight") } }
    var hasOwnSize: Bool { width != Theme.width || startHeight != nil || cardHeight != nil }
    var loginItem: LoginItem
    var loginFailed = false

    @ObservationIgnored private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        playsPop = store.bool(forKey: "playsPop") // off until someone turns it on
        hasSeenWelcome = store.bool(forKey: "hasSeenWelcome")
        showsPorts = store.bool(forKey: "showsPorts")
        let height = { (key: String) -> CGFloat? in (store.object(forKey: key) as? Double).map { max(Theme.lowestHeight, CGFloat($0)) } }
        width = (store.object(forKey: "width") as? Double).map { min(max($0, Theme.widths.lowerBound), Theme.widths.upperBound) } ?? Theme.width
        startHeight = height("startHeight")
        cardHeight = height("cardHeight")
        loginItem = .off
    }
    private func save(_ height: CGFloat?, _ key: String) { if let height { store.set(Double(height), forKey: key) } else { store.removeObject(forKey: key) } }

    /// macOS keeps the real answer, and people can change it in System Settings.
    func refreshLoginItem() {
        loginItem = switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        default: .off
        }
    }

    func setOpensAtLogin(_ wanted: Bool) {
        loginFailed = false
        do { try wanted ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch { loginFailed = true }
        refreshLoginItem()
        if loginItem == .needsApproval || wanted == (loginItem == .on) { loginFailed = false }
    }
    func openLoginSettings() { SMAppService.openSystemSettingsLoginItems() }

    func pop() {
        guard playsPop, let sound = NSSound(named: "Pop") else { return }
        sound.volume = 0.5
        sound.play()
    }
}
