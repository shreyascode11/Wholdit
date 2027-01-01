import AppKit
import SwiftUI
import WholditKit

/// Floats without taking focus from the user's app. It stays open until it is closed,
/// because dragging something onto it starts with a click somewhere else.
private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }
    /// Command-W. The close button of macOS, which this would press, is hidden.
    override func performClose(_ sender: Any?) { close() }
    /// When the last click or key press in this window was, on the clock that counts since the Mac started.
    private(set) var lastUse: TimeInterval = 0
    /// When a different card came. The second click of a double-click was meant for the card before, so it must not press a button on this one.
    var cardChangedAt: () -> TimeInterval = { 0 }
    private var ignoresClick = false
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { ignoresClick = event.clickCount > 1 && cardChangedAt() > lastUse }
        if event.type == .leftMouseDown || event.type == .keyDown { lastUse = ProcessInfo.processInfo.systemUptime }
        if ignoresClick, [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(event.type) { return }
        super.sendEvent(event)
    }
    /// Nothing was clicked or typed anywhere else since.
    var wasUsedLast: Bool {
        let quiet = [CGEventType.leftMouseDown, .keyDown].map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
        return ProcessInfo.processInfo.systemUptime - quiet < lastUse + 0.1
    }
}

/// The window can appear without focus, and its buttons should still work with one click.
private final class FirstClickHost: WindowSizedHost<PanelView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor final class PanelController: NSObject, NSWindowDelegate {
    private let panel: FloatingPanel
    private let state = PanelState()
    private let preferences: Preferences
    private let model: DriveModel
    private let ports: PortModel
    private let files: FileModel
    private let sleep: SleepModel
    private let sounds: SoundModel
    private let focus: FocusModel
    private let format: FormatModel
    private let hidden: HiddenModel
    private let sensors: SensorModel
    private let shortcuts: ShortcutModel
    private let net: NetModel
    private let heat: HeatModel
    private let memory: MemoryModel
    private let update: UpdateModel
    private var freshness: Task<Void, Never>?
    private var closing: Task<Void, Never>?
    private let host: FirstClickHost
    private var heightBeforeDrag: CGFloat = 0
    /// The window opened or closed.
    var onShown: (Bool) -> Void = { _ in }
    var onTour: () -> Void = {}

    init(model: DriveModel, ports: PortModel, files: FileModel, sleep: SleepModel, sounds: SoundModel, focus: FocusModel, preferences: Preferences, update: UpdateModel, format: FormatModel = FormatModel(), hidden: HiddenModel = HiddenModel(), sensors: SensorModel = SensorModel(), shortcuts: ShortcutModel = ShortcutModel(), net: NetModel = NetModel(), heat: HeatModel = HeatModel(), memory: MemoryModel = MemoryModel()) {
        self.net = net
        self.heat = heat
        self.memory = memory
        self.shortcuts = shortcuts
        self.hidden = hidden
        self.sensors = sensors
        self.update = update
        self.format = format
        self.model = model
        self.ports = ports
        self.files = files
        self.sleep = sleep
        self.sounds = sounds
        self.focus = focus
        self.preferences = preferences
        panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: preferences.width, height: 200),
                              styleMask: [.titled, .closable, .resizable, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: true)
        host = FirstClickHost(rootView: PanelView(model: model, ports: ports, files: files, sleep: sleep, sounds: sounds, focus: focus, panel: state, preferences: preferences, update: update, format: format, hidden: hidden, sensors: sensors, shortcuts: shortcuts, net: net, heat: heat, memory: memory, scrolls: true))
        super.init()
        state.startHeight = preferences.startHeight
        state.cardHeight = preferences.cardHeight
        // Not right away: this arrives in the middle of a layout.
        state.onLayout = { [weak self] in Task { self?.fit() } }
        state.onResult = { [weak self] in self?.comeBack() }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(otherAppCameForward), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(anAppClosed), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        panel.delegate = self
        panel.cardChangedAt = { [state] in state.cardChangedAt }
        panel.title = "Wholdit"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { panel.standardWindowButton(button)?.isHidden = true }
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        let drop = DropView(frame: .zero)
        drop.onHover = { [state] in state.isOver = $0 }
        drop.onDrop = { [weak self] in self?.drop($0) }
        let material = Self.material()
        panel.isOpaque = false
        panel.backgroundColor = .clear // or its own corners would show behind ours
        host.rootView.onChoose = { [weak self] in self?.drop($0) }
        host.rootView.onClose = { [weak self] in self?.close() }
        host.rootView.onTour = { [weak self] in self?.close(); self?.state.showsSettings = false; self?.onTour() }
        host.rootView.onNormalSize = { [weak self] in self?.useNormalSize() }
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

    /// Glass where macOS has it, and the material of menus before that. With Reduce Transparency, macOS makes both solid.
    private static func material() -> NSView {
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = Theme.panelCorner
            return glass
        }
        let view = NSVisualEffectView()
        view.material = .popover
        view.state = .active
        view.maskImage = rounded
        return view
    }
    /// Stretches in the middle, so it fits every size of window.
    private static var rounded: NSImage {
        let r = Theme.panelCorner, image = NSImage(size: NSSize(width: r * 2 + 1, height: r * 2 + 1), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        image.resizingMode = .stretch
        return image
    }

    // MARK: Size

    /// `on` is the display the window is about to open on.
    private func fit(on display: NSRect? = nil) {
        guard !isDragged, state.contentHeight > 0 else { return }
        let screen = display ?? panel.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let isStart = host.rootView.isStartScreen, most = max(Theme.lowestHeight, screen.height - Theme.padding), needed = min(most, self.needed)
        let chosen = isStart ? state.startHeight : max(needed, (state.hasLongList ? state.cardHeight : state.shortCardHeight) ?? 0)
        // It keeps its height while it only looks, and gets a new one with the answer.
        let isHeld = host.rootView.isBrief && panel.isVisible, now = (target ?? panel.frame).height
        let height = min(most, isHeld ? max(now, needed) : chosen ?? needed)
        panel.minSize = NSSize(width: Theme.widths.lowerBound, height: isStart ? min(needed, Theme.lowestHeight) : needed)
        panel.maxSize = NSSize(width: Theme.widths.upperBound, height: most)
        var frame = target ?? panel.frame // where it's going, when it's still on the way
        frame.origin.y = frame.maxY - height // the top stays where it is
        frame.size = NSSize(width: preferences.width, height: height)
        if panel.isVisible, frame.minY < screen.minY, frame.maxY <= screen.maxY { frame.origin.y = min(screen.minY, screen.maxY - height) }
        shareRoom(of: height, keepsScene: isHeld)
        guard frame != target ?? panel.frame else { return }
        guard panel.isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { target = nil; return panel.setFrame(frame, display: true) }
        target = frame
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Theme.resize
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(frame, display: true)
        } completionHandler: { [weak self] in MainActor.assumeIsolated { if self?.target == frame { self?.target = nil } } }
    }
    /// While the height changes, the frame of the window is somewhere in between.
    private var target: NSRect?
    /// macOS says "live resize" for our own animation, too.
    private var isDragged: Bool { panel.inLiveResize && target == nil }
    /// With a long list at its normal height.
    private var needed: CGFloat { (Theme.topBar + Theme.scene.height + state.neededHeight).rounded(.up) }
    /// Free height goes to a long list first, and what is left goes to the scene.
    private func shareRoom(of height: CGFloat, keepsScene: Bool = false) {
        let all = max(0, height - needed), room = min(all, max(0, (state.list?.full ?? 0) - PanelState.listHeight))
        let free = keepsScene ? room + min(state.spare, all - room) : all
        if state.needsScrolling != (height < needed) { state.needsScrolling = height < needed }
        guard room != state.listRoom || free - room != state.spare else { return }
        let isInstant = isDragged || !panel.isVisible || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(isInstant ? nil : .easeInOut(duration: Theme.resize)) { (state.listRoom, state.spare) = (room, free - room) }
    }

    func windowWillClose(_ notification: Notification) { (sounds.isShown, state.isShown, shortcuts.isShown, net.isShown, heat.isShown, memory.isShown) = (false, false, false, false, false, false); onShown(false) }
    func windowWillStartLiveResize(_ notification: Notification) { heightBeforeDrag = panel.frame.height }
    func windowDidResize(_ notification: Notification) {
        guard isDragged else { return }
        shareRoom(of: panel.frame.height)
        // Dragging a side, or a corner almost sideways, leaves the height to the content.
        let height = panel.frame.height
        guard abs(height - heightBeforeDrag) > 8 else { return }
        if host.rootView.isStartScreen { state.startHeight = height } else if state.hasLongList { state.cardHeight = height } else { state.shortCardHeight = height }
    }
    func windowDidEndLiveResize(_ notification: Notification) {
        guard target == nil else { return }
        preferences.width = panel.frame.width
        if state.startHeight != preferences.startHeight { preferences.startHeight = state.startHeight }
        if state.cardHeight != preferences.cardHeight { preferences.cardHeight = state.cardHeight }
        Task { fit() }
    }
    /// A double-click on the top edge goes back to the normal size.
    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool { useNormalSize(); return false }
    private func useNormalSize() {
        preferences.width = Theme.width
        (preferences.startHeight, preferences.cardHeight, state.startHeight, state.cardHeight) = (nil, nil, nil, nil)
        state.shortCardHeight = nil
        fit()
    }

    /// Open, and not behind another app's window.
    var isInFront: Bool { panel.isVisible && panel.level == .floating }
    /// After "Show Word" or "Open System Settings", the window would lie on top of what it just showed.
    /// When the user switches apps, it stays, because they may be getting something to drop on it.
    @objc private func otherAppCameForward() {
        guard panel.isVisible, panel.level == .floating, !state.staysInFront else { return }
        Task { [panel] in
            try? await Task.sleep(for: .milliseconds(700)) // macOS counts a click up to half a second late
            if panel.wasUsedLast { panel.level = .normal }
        }
    }
    /// Without taking the focus.
    private func comeBack() {
        guard panel.isVisible, panel.level != .floating else { return }
        panel.level = .floating
        panel.orderFrontRegardless()
    }
    /// For a window that opened because something was dragged over the icon. If it's let go elsewhere, nobody needs the window.
    func closeUnlessSomethingIsDropped() {
        Task { [weak self] in
            while NSEvent.pressedMouseButtons & 1 != 0 { try? await Task.sleep(for: .milliseconds(100)) }
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, self.panel.isVisible, self.host.rootView.isStartScreen, !self.panel.frame.contains(NSEvent.mouseLocation) else { return }
            self.close()
        }
    }
    func close() { panel.close() }
    /// A drop always wins over whatever was being looked at.
    func drop(_ urls: [URL], asksFirst: Bool = false) {
        state.closePages()
        preferences.hasSeenWelcome = true
        format.hide() // a copy goes on by itself
        if !ports.state.isIdle { ports.reset() }
        if !files.state.isIdle { files.reset() }
        if !sleep.state.isIdle { sleep.reset() }
        if !sounds.state.isIdle { sounds.reset() }
        if !focus.state.isIdle { focus.reset() }
        if !hidden.state.isIdle { hidden.reset() }
        if !sensors.state.isIdle { sensors.reset() }
        if !shortcuts.state.isIdle { shortcuts.reset() }
        if !net.state.isIdle { net.reset() }
        if !heat.state.isIdle { heat.reset() }
        if !memory.state.isIdle { memory.reset() }
        if !model.drop(urls, asksFirst: asksFirst) {
            if !model.state.isIdle { model.reset() }
            files.check(urls)
        }
    }

    func openSettings(under icon: NSRect?) {
        open(under: icon)
        state.showsSettings = true
    }

    /// For news nobody asked for: the window appears, but typing keeps going where it went before.
    func showNotice(under icon: NSRect?) {
        state.closePages()
        open(under: icon, takesFocus: false)
    }

    /// The window can stay open for hours, and songs end. Nothing runs while it is closed.
    private func keepFresh() {
        freshness?.cancel()
        freshness = Task { [weak self] in
            while (try? await Task.sleep(for: .seconds(10))) != nil {
                guard let self, self.panel.isVisible else { return }
                self.lookAgain()
            }
        }
    }
    private func lookAgain() {
        if sleep.state.isIdle { sleep.refresh() }
        if hidden.state.isIdle { hidden.refresh() }
        if sensors.state.isIdle { sensors.tick() }
        sounds.updateAges()
        focus.updateAges()
    }
    /// What has closed leaves the list right away, not at the next look.
    @objc private func anAppClosed() {
        guard panel.isVisible else { return }
        closing?.cancel()
        closing = Task { [weak self] in
            // Once for the app, and once for what macOS writes down a moment later.
            for wait in [0.3, 1.5] {
                guard (try? await Task.sleep(for: .seconds(wait))) != nil, let self, self.panel.isVisible else { return }
                self.lookAgain()
            }
        }
    }

    /// What was finished when the window closed is old news when it opens again.
    private func forgetOldResults() {
        state.forceQuestion = nil
        if model.state.isDone { model.reset(); files.reset() } // the file was a disk image, and its disk is out now
        switch files.state { case .free, .clear: files.reset(); default: break }
        if case .released = sleep.state { sleep.reset() }
        if case .stopped = sounds.state { sounds.reset() }
        if focus.state.isClosed { focus.reset() }
        if hidden.state.isClosed { hidden.reset() }
        if sensors.state.isReleased { sensors.reset() }
        if shortcuts.state.isReleased { shortcuts.reset() }
        if net.state.isReleased { net.reset() }
        if heat.state.isReleased { heat.reset() }
        if memory.state.isReleased { memory.reset() }
        if case .finished = format.state { format.hide() }
        if case .free = ports.state { ports.reset() }
        if ports.state.isIdle { state.showsPorts = false }
        if hidden.state.isIdle { state.showsHidden = false }
        if sensors.state.isIdle { state.showsSensors = false }
        state.showsProblems = false
    }

    /// Under the menu bar icon, or near the top right when the icon is hidden.
    func open(under icon: NSRect?, takesFocus: Bool = true) {
        let show = { [panel] in takesFocus ? panel.makeKeyAndOrderFront(nil) : panel.orderFrontRegardless() }
        panel.level = .floating
        (sounds.isShown, state.isShown, shortcuts.isShown, net.isShown, heat.isShown, memory.isShown) = (true, true, true, true, true, true)
        onShown(true)
        sounds.refresh()
        focus.updateAges()
        hidden.refresh()
        sensors.refresh()
        guard !panel.isVisible else { sleep.refresh(); return show() }
        keepFresh()
        forgetOldResults()
        SceneIcons.forget()
        model.refresh()
        format.disksChanged()
        ports.refresh()
        sleep.refresh()
        preferences.refreshLoginItem()
        update.forgetAnswer()
        Task { [update] in await update.checkIfDue() }
        let screen = (icon.flatMap { i in NSScreen.screens.first { $0.frame.intersects(i) } } ?? NSScreen.main)?.visibleFrame ?? .zero
        if takesFocus { state.greet() }
        panel.layoutIfNeeded()
        fit(on: screen)
        let size = panel.frame.size
        let x = icon.map { $0.midX - size.width / 2 } ?? screen.maxX - size.width - Theme.padding
        panel.setFrameTopLeftPoint(NSPoint(x: min(max(x, screen.minX + 8), screen.maxX - size.width - 8), y: (icon?.minY ?? screen.maxY) - 8))
        panel.alphaValue = 0
        show()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        panel.makeFirstResponder(nil) // or the port field would take whatever is being typed
    }
}
