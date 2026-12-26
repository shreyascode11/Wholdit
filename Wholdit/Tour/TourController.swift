import AppKit
import SwiftUI
import WholditKit

/// A window without a frame of its own, because the handle of the plunger sticks out of the card.
private final class TourWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    var onLeave: () -> Void = {}
    override func cancelOperation(_ sender: Any?) { onLeave() }
    override func performClose(_ sender: Any?) { onLeave() }
    /// Only the card has to fit on the screen, not the empty room around it.
    override func constrainFrameRect(_ frame: NSRect, to screen: NSScreen?) -> NSRect { frame }
}
private final class TourHost: NSHostingView<TourView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor final class TourController: NSObject, NSWindowDelegate {
    private let preferences: Preferences
    private var window: NSWindow?
    private var flight: NSWindow?
    /// Where Plunk lives in the menu bar, or `nil` when there was no room.
    var home: () -> NSRect? = { nil }
    /// Plunk is there now.
    var onHome: () -> Void = {}
    /// Someone made it to the end and wants to try it.
    var onPractice: (URL) -> Void = { _ in }

    init(preferences: Preferences) { self.preferences = preferences }

    var isShown: Bool { window != nil }
    #if DEBUG
    /// For `--tour`.
    private(set) var filmed: (window: NSWindow, tour: TourState)?
    var flying: NSWindow? { flight }
    #endif

    func show() {
        if let window { return window.makeKeyAndOrderFront(nil) }
        let tour = TourState(), panel = PanelState()
        preferences.refreshLoginItem()
        panel.greet()
        tour.isIconHidden = home() == nil
        let host = TourHost(rootView: TourView(tour: tour, preferences: preferences, panel: panel, onClose: { [weak self] in self?.leave() }, onPractice: { [weak self] in
            guard let file = Practice.make() else { tour.practiceFailed = true; return }
            self?.close()
            self?.onPractice(file)
        }))
        host.sizingOptions = []
        let window = TourWindow(contentRect: NSRect(origin: .zero, size: TourView.size), styleMask: .borderless, backing: .buffered, defer: false)
        window.title = "Wholdit"
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false // drawn on the card
        window.onLeave = { [weak self] in self?.leave() }
        window.contentView = host
        window.delegate = self
        let screen = NSScreen.main?.visibleFrame ?? .zero, room = TourView.margins
        window.setFrameOrigin(NSPoint(x: screen.midX - TourView.size.width / 2, y: screen.midY - TourView.card.height / 2 - room.bottom))
        self.window = window
        #if DEBUG
        filmed = (window, tour)
        #endif
        NSApp.activate()
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { $0.duration = 0.25; window.animator().alphaValue = 1 }
    }
    func close() { window?.close() }
    /// Plunk flies to its place in the menu bar, so people have seen where that is.
    private func leave() {
        guard let window, flight == nil else { return }
        guard let home = home(), !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return close() }
        let size = NSSize(width: 172, height: 172), card = window.frame.insetBy(dx: TourView.margins.leading, dy: 0)
        let start = NSRect(x: card.midX - size.width / 2, y: window.frame.maxY - TourView.margins.top - 180, width: size.width, height: size.height)
        let plunk = NSWindow(contentRect: start, styleMask: .borderless, backing: .buffered, defer: false)
        plunk.isReleasedWhenClosed = false
        plunk.isOpaque = false
        plunk.backgroundColor = .clear
        plunk.ignoresMouseEvents = true
        plunk.level = .popUpMenu // above the menu bar
        plunk.contentView = NSHostingView(rootView: FlyingPlunk())
        flight = plunk
        plunk.orderFrontRegardless()
        close()
        let side = min(home.height, 18) / FlyingPlunk.share, end = NSRect(x: home.midX - side / 2, y: home.midY - side / 2, width: side, height: side)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.7
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.5, 0, 0.2, 1)
            plunk.animator().setFrame(end, display: true)
        } completionHandler: { [weak self] in MainActor.assumeIsolated { self?.flight?.close(); self?.flight = nil; self?.onHome() } }
    }
    /// However it ends, it doesn't come back by itself.
    func windowWillClose(_ notification: Notification) { preferences.hasSeenWelcome = true; window = nil }
}

/// As large as its window, which gets smaller on the way.
private struct FlyingPlunk: View {
    /// The rest is room for the arms.
    static let share = 0.8
    var body: some View {
        GeometryReader { room in
            PlunkFigure(pose: .rest(.popped)).scaleEffect(room.size.height * Self.share / PlunkGrid.size.height).position(x: room.size.width / 2, y: room.size.height / 2)
        }
        .accessibilityHidden(true)
    }
}
