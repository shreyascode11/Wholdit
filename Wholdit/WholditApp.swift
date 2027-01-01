import AppKit
import WholditKit

@main @MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = DriveModel()
    private let ports = PortModel()
    private let files = FileModel()
    private let sleep = SleepModel()
    private let sounds = SoundModel()
    private let focus = FocusModel()
    private let format = FormatModel()
    private let hidden = HiddenModel()
    private let sensors = SensorModel()
    private let shortcuts = ShortcutModel()
    private let net = NetModel()
    private let heat = HeatModel()
    private let memory = MemoryModel()
    private let preferences = Preferences()
    private let update = UpdateModel.live(current: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
    private var panel: PanelController?
    private lazy var tour = TourController(preferences: preferences)
    private var icon: StatusItemController?
    private var watcher: EjectWatcher?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let folder = Snapshots.folder { return Snapshots.write(to: folder) }
        if let folder = Snapshots.folder("--film") { return Film.record(to: folder, isDark: CommandLine.arguments.contains("dark")) }
        if let folder = Snapshots.folder("--tour") { return Film.tour(to: folder) }
        if let folder = Snapshots.folder("--photos") { return Film.photograph(to: folder) }
        if let folder = Snapshots.folder("--icon") { AppIconView.write(to: folder); return NSApp.terminate(nil) }
        #endif
        NSApp.mainMenu = editMenu()
        let panel = PanelController(model: model, ports: ports, files: files, sleep: sleep, sounds: sounds, focus: focus, preferences: preferences, update: update, format: format, hidden: hidden, sensors: sensors, shortcuts: shortcuts, net: net, heat: heat, memory: memory)
        self.panel = panel
        icon = StatusItemController(
            menu: iconMenu(),
            onClick: { [weak self] in panel.isInFront ? panel.close() : self?.openPanel() },
            // Opens on hover, so there is a big target when the icon is hard to hit.
            onHover: { [weak self] isOver in if isOver, !panel.isInFront { self?.openPanel(forDrop: true); panel.closeUnlessSomethingIsDropped() } },
            onDrop: { [weak self] urls in self?.openPanel(forDrop: true); panel.drop(urls) })
        tour.home = { [weak self] in self?.icon?.frameOnScreen }
        tour.onHome = { [weak self] in
            self?.icon?.highlight(true)
            Task { try? await Task.sleep(for: .milliseconds(450)); if !panel.isInFront { self?.icon?.highlight(false) } }
        }
        panel.onTour = { [weak self] in self?.tour.show() }
        tour.onPractice = { [weak self] file in self?.openPanel(forDrop: true); panel.drop([file]) }
        panel.onShown = { [weak self] in self?.icon?.highlight($0) }
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(drivesChanged), name: name, object: nil)
        }
        // Clicking eject in Finder should tell you who is holding the drive, too.
        model.onNoticed = { [weak self] in self?.panel?.showNotice(under: self?.icon?.frameOnScreen) }
        watcher = EjectWatcher { [model] news in Task { @MainActor in model.noticed(news) } }
        sounds.start()
        focus.start()
        if preferences.hasSeenWelcome { Task { await update.checkIfDue() } } // not before people know what this app is
        NSApp.servicesProvider = self
        // The icon needs a moment to appear. If it stays hidden, the window is the only way in. But nobody asked for a window at login.
        let isLogin = Self.wasOpenedAtLogin
        Task { try? await Task.sleep(for: .seconds(1)); if !preferences.hasSeenWelcome || !isLogin && icon?.frameOnScreen == nil { openPanel() } }
    }

    /// "Check with Wholdit" in Finder's right-click menu. The name has to match project.yml.
    @objc func checkWithWholdit(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !urls.isEmpty else { return }
        openPanel(forDrop: true)
        panel?.drop(urls, asksFirst: true)
    }

    /// macOS says so in the event that opens the app. Only valid while launching.
    private static var wasOpenedAtLogin: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == kAEOpenApplication && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    /// Opening the app again always shows the window, even when the icon is hidden behind the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { openPanel(); return false }

    /// Never visible, but without it Command-V does nothing in the port field, and Command-W and Command-Q do nothing on most cards.
    private func editMenu() -> NSMenu {
        let edit = NSMenu(title: Labels.edit)
        edit.addItem(withTitle: Labels.cut, action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: Labels.copy, action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: Labels.paste, action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: Labels.selectAll, action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu(), item = NSMenuItem()
        item.submenu = edit
        main.addItem(item)
        let window = NSMenu(), windowItem = NSMenuItem()
        window.addItem(withTitle: Labels.settingsMenu, action: #selector(openSettings), keyEquivalent: ",").target = self
        window.addItem(withTitle: Labels.closeWindow, action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: Labels.quitWholdit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        windowItem.submenu = window
        main.addItem(windowItem)
        return main
    }

    /// For a right-click on the icon.
    private func iconMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: Labels.openWholdit, action: #selector(openFromMenu), keyEquivalent: "").target = self
        menu.addItem(withTitle: Labels.settingsMenu, action: #selector(openSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: Labels.quitWholdit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        return menu
    }
    @objc private func openFromMenu() { openPanel() }
    @objc private func openSettings() { panel?.openSettings(under: icon?.frameOnScreen) }

    @objc private func drivesChanged() { model.refresh(); format.disksChanged() }
    /// New people get the tour first, unless they already have something for Wholdit.
    private func openPanel(forDrop: Bool = false) {
        if !forDrop, tour.isShown || !preferences.hasSeenWelcome { return tour.show() }
        tour.close()
        panel?.open(under: icon?.frameOnScreen)
    }
}
