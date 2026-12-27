import ApplicationServices
import class AppKit.NSEvent
import class AppKit.NSRunningApplication
import class AppKit.NSWorkspace
import Foundation

/// A browser tab that plays sound.
public struct PlayingTab: Sendable, Hashable, Identifiable {
    public let id: UUID
    public let title: String
    /// Pinned tabs have no close button.
    public var isPinned = false
    /// With many tabs in a window, the browser switches the button for the sound off.
    public var canMute = true
}

protocol TabControlling: Sendable {
    /// Whether the user gave Wholdit the Accessibility permission.
    var isAllowed: Bool { get }
    /// Shows macOS's own question, which also puts Wholdit on the list in System Settings.
    func askForPermission()
    func openPermissionSettings()
    /// Remembers which windows the browsers have on this desktop, to find them again from another one.
    func noticeWindows() async
    func playing(in browser: ProcessIdentity) async -> [PlayingTab]
    /// Whether the tab is still open and has gone quiet, whatever its title is by now.
    func isQuiet(_ tab: PlayingTab) async -> Bool
    /// Another tab of the same browser plays too.
    func hasCompany(_ tab: PlayingTab) async -> Bool
    /// These say `true` only after checking that it worked.
    func mute(_ tab: PlayingTab) async -> Bool
    func close(_ tab: PlayingTab) async -> Bool
    func show(_ tab: PlayingTab) async
    /// The same as the key on the keyboard. macOS decides who gets it.
    func pressPlayPause() async
}

/// How Chrome and its relatives describe a tab to VoiceOver, for example "Title – Audio playing - Memory usage - 17 MB".
enum TabLabel {
    enum Sound: Sendable, Hashable { case none, playing, muted }

    private typealias Format = (before: String, after: String)
    /// The text around the title. Most languages only add something after it.
    private static func split(_ formats: [String]) -> [Format] { formats.compactMap { f in f.range(of: "$1").map { (String(f[..<$0.lowerBound]), String(f[$0.upperBound...])) } } }
    private static let playing = split(TabPhrases.playing), muted = split(TabPhrases.muted), pinned = split(TabPhrases.pinned)

    /// The page's own title can contain the same words, so the last ones count, and they have to be whole.
    /// The button for the sound is proof. The tab in front lacks it when there are many tabs. Then nothing but the memory in use may follow.
    static func read(_ label: String, buttons: [String]) -> (title: String, sound: Sound, isPinned: Bool) {
        let hasProof = buttons.contains(where: TabPhrases.muteButton.contains)
        func last(_ formats: [Format], in text: String) -> (title: String, end: String.Index)? {
            formats.compactMap { f -> (title: String, end: String.Index)? in
                guard text.hasPrefix(f.before), let found = text.range(of: f.after, options: [.backwards, .literal]) else { return nil }
                let rest = text[found.upperBound...].drop { $0.isWhitespace }
                guard rest.isEmpty || rest.first.map({ "-–—".contains($0) }) == true else { return nil }
                return (String(text[..<found.lowerBound].dropFirst(f.before.count)), found.upperBound)
            }.max { $0.end < $1.end }
        }
        let on = last(playing, in: label), off = last(muted, in: label)
        guard let best = [on, off].compactMap({ $0 }).max(by: { $0.end < $1.end }), hasProof || label[best.end...].isEmpty || label[best.end...].contains(where: \.isNumber) else { return (label, .none, false) }
        let sound: Sound = best.end == on?.end ? .playing : .muted
        if let pin = last(pinned, in: best.title), pin.end == best.title.endIndex { return (pin.title, sound, true) }
        return (best.title, sound, false)
    }
    /// "(3) Inbox" and "(4) Inbox" are the same page.
    static func isSame(_ a: String, _ b: String) -> Bool { withoutCount(a) == withoutCount(b) }
    private static func withoutCount(_ s: String) -> String { s.replacingOccurrences(of: #"^\(\d+\+?\) "#, with: "", options: .regularExpression) }
}

/// Reads tab names and presses the buttons on tabs, through macOS's Accessibility interface. Never looks into a web page.
actor BrowserTabs: TabControlling {
    /// Browsers whose tabs look like Chrome's. Brave and Chrome were tried.
    private static let bundleIDs: Set<String> = ["com.brave.browser", "com.google.chrome", "com.microsoft.edgemac", "org.chromium.chromium"]
    static func supports(bundlePath: String?) -> Bool {
        guard let id = bundlePath.flatMap(Bundle.init(path:))?.bundleIdentifier?.lowercased() else { return false }
        return bundleIDs.contains { id == $0 || id.hasPrefix($0 + ".") } // .beta, .nightly…
    }

    /// The references to interface elements never change, and only this actor uses them.
    private struct Tab: @unchecked Sendable { let browser: ProcessIdentity; let window: AXUIElement; let element: AXUIElement; let title: String; let sound: TabLabel.Sound; let isPinned: Bool; let isSelected: Bool }
    private var known: [UUID: Tab] = [:]
    /// The windows that were seen on any desktop. Only references, no names.
    private var seen: [ProcessIdentity: [Window]] = [:]
    private struct Window: @unchecked Sendable { let element: AXUIElement }
    private let processes: any ProcessInspecting = SystemProcesses()

    nonisolated var isAllowed: Bool { AXIsProcessTrusted() }
    nonisolated func askForPermission() { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
    nonisolated func openPermissionSettings() { if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) } }

    func noticeWindows() {
        let running = NSWorkspace.shared.runningApplications.filter { Self.supports(bundlePath: $0.bundleURL?.path) }.compactMap { processes.snapshot(of: $0.processIdentifier)?.identity }
        seen = seen.filter { running.contains($0.key) }
        for browser in running { _ = windows(of: browser) }
    }
    func playing(in browser: ProcessIdentity) -> [PlayingTab] {
        known = known.filter { $0.value.browser != browser }
        return tabs(of: browser).filter { $0.sound == .playing }.map { tab in
            let id = UUID()
            known[id] = tab
            return PlayingTab(id: id, title: tab.title, isPinned: tab.isPinned, canMute: soundButton(tab.element) != nil)
        }
    }
    func hasCompany(_ tab: PlayingTab) -> Bool { known[tab.id].map { old in tabs(of: old.browser).contains { $0.sound == .playing && !CFEqual($0.element, old.element) } } ?? false }
    func isQuiet(_ tab: PlayingTab) -> Bool { sound(of: tab) == TabLabel.Sound.none }
    private func sound(of tab: PlayingTab) -> TabLabel.Sound? { known[tab.id].flatMap { old in tabs(of: old.browser).first { CFEqual($0.element, old.element) }?.sound } }

    func mute(_ tab: PlayingTab) async -> Bool {
        guard let now = current(tab), now.sound == .playing, let button = soundButton(now.element), press(button) else { return false }
        return await becomes { sound(of: tab) == .muted }
    }

    func close(_ tab: PlayingTab) async -> Bool {
        guard let now = current(tab), now.sound == .playing else { return false }
        var before: AXUIElement?
        if closeButton(now.element) == nil {
            // Tabs in the background often have no close button, so this one comes to the front of its window for a moment.
            before = tabs(of: now.browser).first { CFEqual($0.window, now.window) && $0.isSelected }?.element
            guard !now.isSelected, press(now.element) else { return false }
            _ = await becomes { closeButton(now.element) != nil }
        }
        guard let again = current(tab), again.sound == .playing, let button = closeButton(again.element), press(button) else { if let before { _ = press(before) }; return false }
        // A page may ask whether to leave. Then the tab is still there and in front, and that isn't our decision.
        let isGone = await becomes { !tabs(of: now.browser).contains { CFEqual($0.element, now.element) } }
        if isGone, let before { _ = press(before) }
        return isGone
    }

    /// Both are known by name, so the one can't be pressed instead of the other.
    private func soundButton(_ tab: AXUIElement) -> AXUIElement? { buttons(tab).first { TabPhrases.muteButton.contains(text($0)) && (value($0, kAXEnabledAttribute) as? NSNumber)?.boolValue == true } }
    private func closeButton(_ tab: AXUIElement) -> AXUIElement? { buttons(tab).last.flatMap { TabPhrases.muteButton.contains(text($0)) ? nil : $0 } }

    func show(_ tab: PlayingTab) {
        guard let now = current(tab) else { return }
        _ = press(now.element)
        AXUIElementSetAttributeValue(now.window, kAXMainAttribute as CFString, kCFBooleanTrue) // or another desktop stays where it is
        AXUIElementPerformAction(now.window, kAXRaiseAction as CFString)
    }

    func pressPlayPause() async {
        let playKey = 16 // NX_KEYTYPE_PLAY
        for isDown in [true, false] {
            let state = isDown ? 0xA : 0xB
            let event = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)), timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: 0, context: nil, subtype: 8, data1: playKey << 16 | state << 8, data2: -1)
            event?.cgEvent?.post(tap: .cghidEventTap)
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    // MARK: Reading

    /// The same tab as it is now. `nil` when the browser was restarted, or when the tab shows another page.
    private func current(_ tab: PlayingTab) -> Tab? {
        guard let old = known[tab.id] else { return nil }
        return tabs(of: old.browser).first { CFEqual($0.element, old.element) && TabLabel.isSame($0.title, old.title) }
    }

    private func tabs(of browser: ProcessIdentity) -> [Tab] {
        guard processes.snapshot(of: browser.pid)?.identity == browser else { seen[browser] = nil; return [] }
        return windows(of: browser).flatMap { window -> [Tab] in
            let found = Self.once(tabElements(window, depth: 0), CFEqual)
            let selected = found.filter { (value($0, kAXValueAttribute) as? NSNumber)?.boolValue == true }
            return found.map { e in
                let (title, sound, isPinned) = TabLabel.read(text(e), buttons: buttons(e).map(text))
                return Tab(browser: browser, window: window, element: e, title: title, sound: sound, isPinned: isPinned, isSelected: selected.contains { CFEqual($0, e) })
            }
        }
    }
    /// macOS lists only the windows on the desktop in front. The main one is known from everywhere, and a window that was seen before still answers.
    private func windows(of browser: ProcessIdentity) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(browser.pid)
        AXUIElementSetMessagingTimeout(app, 1) // a browser that hangs must not hang us
        var found = elements(app, kAXWindowsAttribute)
        for name in [kAXMainWindowAttribute, kAXFocusedWindowAttribute] { if let window = value(app, name), CFGetTypeID(window) == AXUIElementGetTypeID() { found.append(window as! AXUIElement) } }
        for old in seen[browser] ?? [] {
            var role: AnyObject? // no answer in time is not the same as closed
            if AXUIElementCopyAttributeValue(old.element, kAXRoleAttribute as CFString, &role) != .invalidUIElement { found.append(old.element) }
        }
        let all = Self.once(found, CFEqual)
        for window in all { AXUIElementSetMessagingTimeout(window, 1) }
        seen[browser] = all.map(Window.init)
        return all
    }
    /// A browser in full screen lists every tab four times.
    static func once<T>(_ all: [T], _ isSame: (T, T) -> Bool) -> [T] { all.reduce(into: []) { found, new in if !found.contains(where: { isSame($0, new) }) { found.append(new) } } }
    private func tabElements(_ e: AXUIElement, depth: Int) -> [AXUIElement] {
        if value(e, kAXSubroleAttribute) as? String == "AXTabButton" { return [e] }
        // Pages can be huge, and what is in them is none of our business.
        if depth > 20 { return [] }
        if value(e, kAXRoleAttribute) as? String == "AXWebArea" { return [] }
        return elements(e, kAXChildrenAttribute).flatMap { tabElements($0, depth: depth + 1) }
    }
    private func buttons(_ tab: AXUIElement) -> [AXUIElement] { elements(tab, kAXChildrenAttribute).filter { value($0, kAXRoleAttribute) as? String == kAXButtonRole } }
    private func text(_ e: AXUIElement) -> String { value(e, kAXTitleAttribute) as? String ?? "" }
    private func elements(_ e: AXUIElement, _ name: String) -> [AXUIElement] { value(e, name) as? [AXUIElement] ?? [] }
    private func value(_ e: AXUIElement, _ name: String) -> AnyObject? {
        var found: AnyObject?
        return AXUIElementCopyAttributeValue(e, name as CFString, &found) == .success ? found : nil
    }
    private func press(_ e: AXUIElement) -> Bool { AXUIElementPerformAction(e, kAXPressAction as CFString) == .success }
    private func becomes(_ check: () -> Bool) async -> Bool {
        for _ in 0..<25 { if check() { return true }; try? await Task.sleep(for: .milliseconds(100)) }
        return check()
    }
}
