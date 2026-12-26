import AppKit
import SwiftUI
import WholditKit

@MainActor final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let onClick: () -> Void
    /// For a right-click.
    private let menu: NSMenu

    init(menu: NSMenu, onClick: @escaping () -> Void, onHover: @escaping (Bool) -> Void, onDrop: @escaping ([URL]) -> Void) {
        self.onClick = onClick
        self.menu = menu
        super.init()
        guard let button = item.button else { return }
        button.image = Self.plunk()
        button.toolTip = Labels.openPanel
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        let drop = ClickThroughDropView(frame: button.bounds)
        drop.autoresizingMask = [.width, .height]
        drop.onHover = onHover
        drop.onDrop = onDrop
        button.addSubview(drop)
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        guard event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true else { return onClick() }
        // With a menu, the next click opens it. Without one, clicks come back here.
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
        highlight(isOpen)
    }

    private var isOpen = false
    /// Like a system menu: dark while its window is open.
    func highlight(_ isOpen: Bool) {
        self.isOpen = isOpen
        // Not right away: the end of the click would switch it off again.
        DispatchQueue.main.async { [item] in item.button?.highlight(isOpen) }
    }

    /// A template image, so macOS picks the colour that fits the menu bar.
    static func plunk() -> NSImage {
        let height: CGFloat = 17, scale = height / PlunkGrid.size.height
        let shape = PlunkGrid.silhouette.applying(CGAffineTransform(scaleX: scale, y: scale)).cgPath
        let image = NSImage(size: NSSize(width: PlunkGrid.size.width * scale, height: height), flipped: true) { _ in
            NSGraphicsContext.current?.cgContext.addPath(shape)
            NSGraphicsContext.current?.cgContext.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = Labels.openPanel
        return image
    }

    /// Where the icon is, or `nil` when it is hidden, for example behind the notch.
    var frameOnScreen: NSRect? {
        guard item.isVisible, let window = item.button?.window, window.occlusionState.contains(.visible) else { return nil }
        return window.frame
    }
}
