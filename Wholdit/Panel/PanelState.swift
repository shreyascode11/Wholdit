import AppKit
import Observation
import SwiftUI
import WholditKit

/// What only the window knows: a drag over it, its size, and what is unfolded in it.
@MainActor @Observable final class PanelState {
    var isOver = false
    /// The window is open. Plunk rests while it isn't.
    var isShown = true
    var showsSettings = false
    /// Whether the numbers and paths are unfolded under the card.
    var showsDetails = false
    /// The practice file could not be made.
    var practiceFailed = false
    /// The blocker that the user is asked about before it is forced to quit.
    var forceQuestion: UUID?
    /// The button appears where "Force Quit…" was, so a double-click must not press it.
    private(set) var canConfirmForce = false
    func askAboutForce(_ blocker: Blocker, afterDelay: Bool = true) {
        (canConfirmForce, forceQuestion) = (!afterDelay, blocker.id)
        if afterDelay { Task { try? await Task.sleep(for: .milliseconds(600)); canConfirmForce = true } }
    }
    /// The holder whose command was just copied.
    private(set) var copied: UUID?
    func copy(_ text: String, for holder: UUID) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = holder
        AccessibilityNotification.Announcement(Labels.copied).post()
        Task { try? await Task.sleep(for: .seconds(2)); if copied == holder { copied = nil } }
    }
    /// How tall the user made the start screen, and cards with a long list. `nil` means as tall as the content.
    var startHeight: CGFloat?
    var cardHeight: CGFloat?
    /// A short card can be dragged taller too, but that ends with the card.
    @ObservationIgnored var shortCardHeight: CGFloat?
    /// A list that scrolls on a card: how tall it is in full, and how tall it is drawn.
    @ObservationIgnored private(set) var list: (full: CGFloat, drawn: CGFloat)?
    static let listHeight: CGFloat = 300
    /// What a taller window adds to that list.
    var listRoom: CGFloat = 0
    /// Everything on the card, with a long list at its normal height.
    var neededHeight: CGFloat { contentHeight - (list.map { $0.drawn - min($0.full, Self.listHeight) } ?? 0) }
    var hasLongList: Bool { (list?.full ?? 0) > Self.listHeight }
    func listChanged(full: CGFloat? = nil, drawn: CGFloat? = nil) {
        list = (full ?? list?.full ?? 0, drawn ?? list?.drawn ?? 0)
        onLayout?()
    }
    func listIsGone() { list = nil; listRoom = 0; onLayout?() }
    func cardChanged(to id: String) {
        shortCardHeight = nil
        showsDetails = false
        if id != CardInfo.forceID { forceQuestion = nil }
        onLayout?()
    }
    /// The scene grows into the room that a tall window leaves.
    var sceneHeight: CGFloat { Theme.scene.height + min(Theme.scene.height * 0.8, spare * 0.6) }
    /// Where Plunk looks: at the pointer while it is over the window.
    private(set) var gaze = CGSize.zero
    private(set) var opened = 0
    /// Height that the window has and the content does not need.
    var spare: CGFloat = 0
    @ObservationIgnored private var greets = false
    /// How tall the part under the scene wants to be, and who has to know.
    @ObservationIgnored private(set) var contentHeight: CGFloat = 0
    @ObservationIgnored var onLayout: (() -> Void)?
    /// There is a result to see, in case the window had stepped aside.
    @ObservationIgnored var onResult: (() -> Void)?
    /// The app that is about to come forward has something to drag onto this window.
    @ObservationIgnored private var staysUntil: TimeInterval = 0
    func stayInFront() { staysUntil = ProcessInfo.processInfo.systemUptime + 3 }
    var staysInFront: Bool { ProcessInfo.processInfo.systemUptime < staysUntil }
    private var screenHeight: CGFloat = 1000

    func greet() { greets = true; opened += 1 }
    func takeGreeting() -> Bool { defer { greets = false }; return greets }
    func contentChanged(_ height: CGFloat? = nil) { if let height { contentHeight = height.rounded(.up) }; onLayout?() }
    /// `nil` when the pointer has left. Rounded, so that small moves cost nothing.
    func look(at pointer: CGPoint?, width: CGFloat) {
        var new = CGSize.zero
        if let pointer {
            let x = pointer.x - width / 2, y = pointer.y - Theme.topBar - sceneHeight * 0.7, far = max(1, hypot(x, y)), reach = min(1, far / 80)
            new = CGSize(width: (x / far * reach * 8).rounded() / 2, height: (y / far * reach * 5).rounded() / 2)
        }
        if new != gaze { gaze = new }
    }

    func fit(screenHeight: CGFloat) { self.screenHeight = screenHeight }
    /// How many rows a long list shows before it scrolls, so that the last buttons stay on small displays.
    /// The half row hints that there is more. Everything but the drives and ports needs up to 694 points, and 834 with the ports unfolded.
    /// Apps that jumped to the front add up to 124.
    /// In a window with a height of its own, lists are whole and the window scrolls.
    func rowsShown(portsOpen: Bool, jumps: Int = 0) -> Double {
        if startHeight != nil { return .infinity }
        let rows = (screenHeight - (portsOpen ? 834 : 694) - (jumps == 0 ? 0 : 44 + Theme.row * CGFloat(min(jumps, 2)))) / Theme.row / (portsOpen ? 2 : 1)
        return min(4.5, max(1.5, (rows - 0.5).rounded(.down) + 0.5))
    }
}
