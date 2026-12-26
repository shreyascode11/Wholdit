import AppKit
import WholditKit

@main @MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = DriveModel()
    private var panel: PanelController?
    private var icon: StatusItemController?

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
        #endif
        let panel = PanelController(model: model)
        self.panel = panel
        icon = StatusItemController(
            onClick: { [weak self] in panel.isOpen ? panel.close() : self?.openPanel() },
            // Opens on hover, so there is a big target when the icon is hard to hit.
            onHover: { [weak self] isOver in if isOver { self?.openPanel() } },
            onDrop: { [weak self] urls in self?.openPanel(); self?.model.drop(urls) })
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(drivesChanged), name: name, object: nil)
        }
        // The icon needs a moment to appear. If it stays hidden, the window is the only way in.
        Task { try? await Task.sleep(for: .seconds(1)); if icon?.frameOnScreen == nil { openPanel() } }
    }

    /// Opening the app again always shows the window, even when the icon is hidden behind the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { openPanel(); return false }

    @objc private func drivesChanged() { model.refresh() }
    private func openPanel() { panel?.open(under: icon?.frameOnScreen) }
}
