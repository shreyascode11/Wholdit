import AppKit
import WholditKit

@MainActor final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let onClick: () -> Void

    init(onClick: @escaping () -> Void, onHover: @escaping (Bool) -> Void, onDrop: @escaping ([URL]) -> Void) {
        self.onClick = onClick
        super.init()
        guard let button = item.button else { return }
        // Plunk replaces this symbol in Milestone 5.
        let image = NSImage(systemSymbolName: "eject.fill", accessibilityDescription: Labels.openPanel)
        image?.isTemplate = true
        button.image = image
        button.toolTip = Labels.openPanel
        button.target = self
        button.action = #selector(clicked)
        let drop = ClickThroughDropView(frame: button.bounds)
        drop.autoresizingMask = [.width, .height]
        drop.onHover = onHover
        drop.onDrop = onDrop
        button.addSubview(drop)
    }

    @objc private func clicked() { onClick() }

    /// Where the icon is, or `nil` when it is hidden, for example behind the notch.
    var frameOnScreen: NSRect? {
        guard item.isVisible, let window = item.button?.window, window.occlusionState.contains(.visible) else { return nil }
        return window.frame
    }
}
