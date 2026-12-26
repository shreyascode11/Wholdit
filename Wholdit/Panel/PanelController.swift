import AppKit
import SwiftUI
import WholditKit

/// Floats without taking focus from the user's app. It stays open until it is closed,
/// because dragging something onto it starts with a click somewhere else.
private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }
}

@MainActor final class PanelController {
    private let panel: FloatingPanel
    private let hover = HoverState()
    private let model: DriveModel

    init(model: DriveModel) {
        self.model = model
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
        drop.onHover = { [hover] in hover.isOver = $0 }
        drop.onDrop = { [model] in model.drop($0) }
        let material = NSVisualEffectView()
        material.material = .popover
        material.state = .active
        let host = NSHostingView(rootView: PanelView(model: model, hover: hover))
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

    /// Under the menu bar icon, or near the top right when the icon is hidden.
    func open(under icon: NSRect?) {
        guard !panel.isVisible else { return panel.makeKeyAndOrderFront(nil) }
        model.refresh()
        panel.layoutIfNeeded()
        let size = panel.frame.size
        let screen = (icon.flatMap { i in NSScreen.screens.first { $0.frame.intersects(i) } } ?? NSScreen.main)?.visibleFrame ?? .zero
        let x = icon.map { $0.midX - size.width / 2 } ?? screen.maxX - size.width - Theme.padding
        panel.setFrameTopLeftPoint(NSPoint(x: min(max(x, screen.minX + 8), screen.maxX - size.width - 8), y: (icon?.minY ?? screen.maxY) - 8))
        panel.makeKeyAndOrderFront(nil)
    }
}

@MainActor @Observable final class HoverState { var isOver = false }
