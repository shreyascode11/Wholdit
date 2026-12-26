import AppKit
import SwiftUI
import WholditKit

/// Floats without taking focus from the user's app. It stays open until it is closed,
/// because dragging something onto it starts with a click somewhere else.
private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }
}

/// The window can appear without focus, and its buttons should still work with one click.
private final class FirstClickHost: NSHostingView<PanelView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor final class PanelController {
    private let panel: FloatingPanel
    private let state = PanelState()
    private let preferences: Preferences
    private let model: DriveModel
    private let ports: PortModel
    private let files: FileModel
    private let sleep: SleepModel
    private var freshness: Task<Void, Never>?

    init(model: DriveModel, ports: PortModel, files: FileModel, sleep: SleepModel, preferences: Preferences) {
        self.model = model
        self.ports = ports
        self.files = files
        self.sleep = sleep
        self.preferences = preferences
        panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: Theme.width, height: 200),
                              styleMask: [.titled, .closable, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: true)
        panel.title = "Wholdit"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.miniaturizeButton, .zoomButton] { panel.standardWindowButton(button)?.isHidden = true }
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        let drop = DropView(frame: .zero)
        drop.onHover = { [state] in state.isOver = $0 }
        drop.onDrop = { [weak self] in self?.drop($0) }
        let material = NSVisualEffectView()
        material.material = .popover
        material.state = .active
        let host = FirstClickHost(rootView: PanelView(model: model, ports: ports, files: files, sleep: sleep, panel: state, preferences: preferences))
        host.rootView.onChoose = { [weak self] in self?.drop($0) }
        for view in [material, host] {
            view.translatesAutoresizingMaskIntoConstraints = false
            drop.addSubview(view)
            NSLayoutConstraint.activate([view.leadingAnchor.constraint(equalTo: drop.leadingAnchor), view.trailingAnchor.constraint(equalTo: drop.trailingAnchor),
                                         view.topAnchor.constraint(equalTo: drop.topAnchor), view.bottomAnchor.constraint(equalTo: drop.bottomAnchor)])
        }
        panel.contentView = drop
    }

    #if DEBUG
    /// The real window, for `--snapshots`.
    var windowForSnapshots: NSWindow { panel }
    #endif

    var isOpen: Bool { panel.isVisible }
    func close() { panel.close() }
    /// A drop always wins over whatever was being looked at.
    func drop(_ urls: [URL]) {
        state.showsSettings = false
        preferences.hasSeenWelcome = true
        if !ports.state.isIdle { ports.reset() }
        if !files.state.isIdle { files.reset() }
        if !sleep.state.isIdle { sleep.reset() }
        if !model.drop(urls) {
            if !model.state.isIdle { model.reset() }
            files.check(urls)
        }
    }

    /// For news nobody asked for: the window appears, but typing keeps going where it went before.
    func showNotice(under icon: NSRect?) {
        state.showsSettings = false
        open(under: icon, takesFocus: false)
    }

    /// The window can stay open for hours, and songs end. Nothing runs while it is closed.
    private func keepFresh() {
        freshness?.cancel()
        freshness = Task { [weak self] in
            while (try? await Task.sleep(for: .seconds(10))) != nil {
                guard let self, self.panel.isVisible else { return }
                if self.sleep.state.isIdle { self.sleep.refresh() }
            }
        }
    }

    /// Under the menu bar icon, or near the top right when the icon is hidden.
    func open(under icon: NSRect?, takesFocus: Bool = true) {
        let show = { [panel] in takesFocus ? panel.makeKeyAndOrderFront(nil) : panel.orderFrontRegardless() }
        guard !panel.isVisible else { sleep.refresh(); return show() }
        keepFresh()
        if model.state.isDone { model.reset() } // old news by now
        model.refresh()
        ports.refresh()
        sleep.refresh()
        preferences.refreshLoginItem()
        let screen = (icon.flatMap { i in NSScreen.screens.first { $0.frame.intersects(i) } } ?? NSScreen.main)?.visibleFrame ?? .zero
        state.fit(screenHeight: screen.height)
        panel.layoutIfNeeded()
        let size = panel.frame.size
        let x = icon.map { $0.midX - size.width / 2 } ?? screen.maxX - size.width - Theme.padding
        panel.setFrameTopLeftPoint(NSPoint(x: min(max(x, screen.minX + 8), screen.maxX - size.width - 8), y: (icon?.minY ?? screen.maxY) - 8))
        panel.alphaValue = 0
        show()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        panel.makeFirstResponder(nil) // or the port field would take whatever is being typed
    }
}
